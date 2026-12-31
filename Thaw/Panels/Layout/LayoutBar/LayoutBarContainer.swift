//
//  LayoutBarContainer.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Algorithms
import AsyncAlgorithms
import Cocoa
import Combine
import MenuBarModel

/// The view that arranges one section's item views inside the layout editor.
///
/// Places subviews by frame in one left-to-right sweep, wrapped onto rows when
/// rowWidth is set, and publishes the extent
/// through two size pins, so reorders animate per view while the stack still
/// sees a defined size.
final class LayoutBarContainer: NSView {
    private static let diagLog = DiagLog(category: "LayoutBarContainer")

    /// The overlay grip views, one per detected cluster.
    var groupHandleViews = [MenuBarItemGroupOrigin: LayoutBarGroupHandleView]()

    /// The pair of constraints whose constants are rewritten at the end of each
    /// layout pass to publish how much room this section currently needs.
    ///
    /// The container's only statement of its size. Lazy because the anchors
    /// need self; kept so a pass mutates a constant, not the constraint graph.
    lazy var sizePins: (width: NSLayoutConstraint, height: NSLayoutConstraint) = {
        let width = widthAnchor.constraint(equalToConstant: 0)
        let height = heightAnchor.constraint(equalToConstant: 0)
        NSLayoutConstraint.activate([width, height])
        return (width, height)
    }()

    /// Weak: the app state outlives the settings window that owns this view.
    private(set) weak var appState: AppState?

    /// The menu bar section this container stands for. Every item view it holds
    /// is currently assigned to that section.
    let section: MenuBarSection.Name

    /// Whether the next layout pass moves already-parented views through their
    /// animator proxies instead of snapping them to their new frames.
    ///
    /// One-shot: every pass resets it to true, so clear it right before a pass
    /// that must not animate, as drag bookkeeping does.
    var animatesNextLayoutPass = false

    /// Whether model-driven refreshes are allowed to replace arrangedViews.
    ///
    /// A drag clears this so a refresh cannot discard the preview. Refreshes
    /// are dropped, not queued, so restoring it re-reads the cache.
    var acceptsViewUpdates = true {
        didSet {
            guard acceptsViewUpdates, !oldValue else { return }
            rebuildViews()
        }
    }

    /// The room a row has when the bar wraps its items onto several rows; nil keeps them on one.
    var rowWidth: CGFloat? {
        didSet {
            guard oldValue != rowWidth else { return }
            animatesNextLayoutPass = false
            reflowViews()
        }
    }

    /// Where the last layout pass put each arranged view, by index.
    var flow = LayoutBarRowFlow(widths: [], leads: [], rowHeight: 0, rowWidth: nil)

    /// The item views this container positions, in the order they are drawn.
    ///
    /// Index zero is leftmost. Each assignment reflows against the previous
    /// contents, detaching dropped views and animating moved ones.
    var arrangedViews = [LayoutBarArrangedView]() {
        didSet {
            // The membership of the views is one of the two inputs to group
            // resolution, so the memo is stale before the reflow reads it.
            cachedResolvedGroups = nil
            reflowViews(replacing: oldValue)
        }
    }

    /// The last answer from resolvedGroups() and the group set it was
    /// computed against.
    ///
    /// Asked for on every draw and drag update but only invalidated by an
    /// arrangement swap or group edit. The stored set covers the gap before
    /// the group observer fires.
    var cachedResolvedGroups: (groupSet: MenuBarItemGroupSet, groups: [ResolvedGroup])?

    /// The shared poll for hung owner processes, live only while the container
    /// is in a window. Each tick asks the window server once per distinct owner
    /// PID and pushes the answer into every item view that PID owns.
    private var unresponsiveOwnerPoller: AnyCancellable?

    private var cancellables = Set<AnyCancellable>()

    /// Observes enableAlwaysHiddenSection and enableExperimentalSystemItemHiding,
    /// which are @Observable and so cannot join the Combine pipeline.
    private var advancedSettingsObservationTask: Task<Void, Never>?

    isolated deinit {
        advancedSettingsObservationTask?.cancel()
        unresponsiveOwnerPoller?.cancel()
    }

    /// Creates an empty container bound to one section of the layout editor.
    ///
    /// Not registered for dragging: the wrapping padding view receives drops
    /// and decides which container the cursor is over.
    ///
    /// - Parameters:
    ///   - appState: State container the item cache and settings are read from.
    ///   - section: The section this container represents.
    init(appState: AppState, section: MenuBarSection.Name) {
        self.appState = appState
        self.section = section
        super.init(frame: .zero)
        self.translatesAutoresizingMaskIntoConstraints = false
        unregisterDraggedTypes()
        subscribeToModelUpdates()
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Tracks the last known notch state to avoid redundant badge updates.
    private var lastScreenHasNotch: Bool?

    /// Runs the hung-owner poll only while there is a window to draw into.
    ///
    /// A closed but retained editor must not keep the window server busy.
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard window != nil else {
            unresponsiveOwnerPoller = nil
            return
        }
        guard unresponsiveOwnerPoller == nil else {
            return
        }
        unresponsiveOwnerPoller = Timer.publish(every: 2, tolerance: 0.5, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                self?.pollUnresponsiveOwners()
            }
    }

    /// Asks the window server about each distinct owner once and fans the
    /// answer out to that owner's item views.
    ///
    /// IPC is bounded by distinct owners, not views; a view redraws only when
    /// its flag flips.
    private func pollUnresponsiveOwners() {
        let itemViews = arrangedViews.compactMap { $0 as? LayoutBarItemView }
        guard !itemViews.isEmpty else { return }

        let switches = LinkedMenuBarSwitch()
        let unresponsivePIDs = Set(itemViews.map(\.item.ownerPID))
            .filter { Bridging.isProcessUnresponsive($0) }
        for view in itemViews {
            view.isOwnerUnresponsive = unresponsivePIDs.contains(view.item.ownerPID)
            view.visibilityLimit = appState.flatMap {
                LayoutBarVisibilityLimit.limit(for: view.item, in: section, appState: $0, switches: switches)
            }
        }
    }

    /// Updates the badge view's color info when the screen changes (notch detection)
    private func updateBadgeForScreenChange() {
        let currentHasNotch = NSScreen.screenWithActiveMenuBar?.hasNotch ?? false
        if lastScreenHasNotch != currentHasNotch {
            lastScreenHasNotch = currentHasNotch
            if let badgeView = arrangedViews.first(where: { $0.isNewItemsBadge }) {
                badgeView.averageColorInfo = appState.flatMap { MenuBarStyleTint.currentBackground(appState: $0) }
            }
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        if isDropTarget {
            // Drop-target highlight: an accent band along the container's
            // leading edge, aligned with the gutter title it lights up.
            let band = NSRect(x: bounds.minX, y: bounds.minY, width: 3, height: bounds.height)
            NSColor.controlAccentColor.withAlphaComponent(0.9).setFill()
            NSBezierPath(rect: band).fill()
        }
        if let marker = dropMarker() {
            LayoutBarDropMarker.draw(atX: marker.x, in: marker.band)
        }
        for memberIndices in groupedMemberIndices() {
            // A bundle's members may be scattered; draw one rounded background
            // per contiguous sub-run so the chrome never encloses foreign items
            // that happen to sit between members. One handle still moves them all.
            for run in Self.contiguousRuns(of: memberIndices).flatMap(flow.splitByRow) {
                let views = run.compactMap { arrangedViews.indices.contains($0) ? arrangedViews[$0] : nil }
                guard let first = views.first else {
                    continue
                }
                let union = views.dropFirst().reduce(first.frame) { $0.union($1.frame) }
                let rect = union
                    .insetBy(dx: -GroupChrome.horizontalPadding, dy: -GroupChrome.verticalPadding)
                    .intersection(bounds)
                guard !rect.isNull, !rect.isEmpty else {
                    continue
                }
                let path = NSBezierPath(
                    roundedRect: rect,
                    xRadius: GroupChrome.cornerRadius,
                    yRadius: GroupChrome.cornerRadius
                )
                NSColor.secondaryLabelColor.withAlphaComponent(GroupChrome.fillAlpha).setFill()
                path.fill()
                NSColor.separatorColor.withAlphaComponent(GroupChrome.strokeAlpha).setStroke()
                path.lineWidth = GroupChrome.strokeWidth
                path.stroke()
            }
        }
    }

    /// Projects current assignments onto cached items, reusing existing views.
    /// Updates are deferred while dragging so a refresh cannot overwrite the drag.
    func rebuildViews() {
        guard
            let appState,
            acceptsViewUpdates
        else {
            return
        }
        let runningApplications = RunningApplications.shared.applications
        let displayedItems = LayoutDisplayedItems.items(
            in: section,
            appState: appState,
            runningApplications: runningApplications
        )

        refreshArrangedViews(for: displayedItems, runningApplications: runningApplications)
        DiagnosticLines.logLayoutTiles(section: section, items: displayedItems, imageCache: appState.imageCache)
    }

    /// Where a group dragged by its handle would be inserted, while it hovers here.
    var groupDropMarkerX: CGFloat? {
        didSet {
            guard oldValue != groupDropMarkerX else { return }
            needsDisplay = true
        }
    }

    /// Whether a drag is hovering this container; drives the drop-target highlight.
    var isDropTarget = false {
        didSet {
            guard oldValue != isDropTarget else { return }
            needsDisplay = true
        }
    }

    /// Rebuilds add and remove item views, so the Layout selection rereads the bar.
    override func didAddSubview(_ subview: NSView) {
        super.didAddSubview(subview)
        scheduleSelectionSync()
    }

    override func willRemoveSubview(_ subview: NSView) {
        super.willRemoveSubview(subview)
        scheduleSelectionSync()
    }
}

extension LayoutBarContainer {
    /// Wires up everything that can invalidate the arrangement: the item cache,
    /// group membership, the badge's backdrop color, and the app and screen
    /// changes that none of those publishers observe on their own.
    private func subscribeToModelUpdates() {
        var subscriptions = Set<AnyCancellable>()

        if let appState {
            // MenuBarItemManager is @Observable; one Observations sequence
            // covers the pair.
            let rebuildTask = Task { @MainActor [weak self, itemManager = appState.itemManager, mirrored = appState.mirroredLayout] in
                let changes = Observations {
                    (itemManager.itemCache, itemManager.newItemsPlacement,
                     MenuBarItemIconChoices.shared.revision, mirrored?.barContents)
                }
                for await _ in changes {
                    guard let self else { return }
                    rebuildViews()
                }
            }
            AnyCancellable { rebuildTask.cancel() }
                .store(in: &subscriptions)

            // @Published emits before the property changes. Rebuild on the
            // next run-loop turn, using the committed assignment and order.
            appState.menuBarManager.sectionLayoutChanges
                .receive(on: RunLoop.main)
                .sink { [weak self] _ in
                    guard let self else { return }
                    rebuildViews()
                }
                .store(in: &subscriptions)

            // These settings are @Observable, so they are observed separately
            // and rerun the same re-arrangement.
            let layoutSettings = appState.settings.layout
            advancedSettingsObservationTask?.cancel()
            advancedSettingsObservationTask = Task { @MainActor [weak self] in
                let changes = Observations {
                    (layoutSettings.enableAlwaysHiddenSection, layoutSettings.enableExperimentalSystemItemHiding)
                }
                for await _ in changes {
                    guard let self else { return }
                    rebuildViews()
                }
            }

            // Group edits touch no item, so the cache observer misses them.
            // Skipped while a drag has frozen updates. The first value is the
            // current one, so it is dropped.
            let groupSetTask = Task { @MainActor [weak self, itemGroupManager = appState.itemGroupManager] in
                let changes = Observations { itemGroupManager.groupSet }.removeDuplicates().dropFirst()
                for await _ in changes {
                    guard let self else { return }
                    // Dropped even while frozen: the deferred thaw rebuilds the
                    // arrangement, but nothing in between may serve the old
                    // groups either.
                    cachedResolvedGroups = nil
                    guard acceptsViewUpdates else { continue }
                    needsLayout = true
                    needsDisplay = true
                }
            }
            AnyCancellable { groupSetTask.cancel() }
                .store(in: &subscriptions)

            // Switching the Thaw icon off or on changes no position and no
            // inventory, so nothing else here would rebuild for it.
            let showThawIconTask = Task { @MainActor [weak self, generalSettings = appState.settings.general] in
                let changes = Observations { generalSettings.showThawIcon }.removeDuplicates().dropFirst()
                for await _ in changes {
                    guard let self else { return }
                    rebuildViews()
                }
            }
            AnyCancellable { showThawIconTask.cancel() }
                .store(in: &subscriptions)

            // The badge is inked against the tinted bar like its neighbours.
            let badgeColorTask = Task { @MainActor [weak self, menuBarManager = appState.menuBarManager, appearanceManager = appState.appearanceManager] in
                let changes = Observations {
                    MenuBarStyleTint.background(
                        menuBarManager.averageColorInfo,
                        tintedBy: appearanceManager.configuration.current
                    )
                }.removeDuplicates()
                for await colorInfo in changes {
                    guard let self else { return }
                    if let badgeView = arrangedViews.first(where: { $0.isNewItemsBadge }) {
                        badgeView.averageColorInfo = colorInfo
                    }
                }
            }
            AnyCancellable { badgeColorTask.cancel() }
                .store(in: &subscriptions)

            appState.displayEnvironment.settlements
                .sink { [weak self] _ in
                    guard let self else { return }
                    // Force update badge's color info and redraw when screen changes
                    if let badgeView = arrangedViews.first(where: { $0.isNewItemsBadge }) {
                        badgeView.averageColorInfo = MenuBarStyleTint.currentBackground(appState: appState)
                    }
                }
                .store(in: &subscriptions)

            Publishers.Merge(
                NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didLaunchApplicationNotification),
                NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didTerminateApplicationNotification)
            )
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self else { return }
                rebuildViews()
            }
            .store(in: &subscriptions)

            NotificationCenter.default
                .publisher(for: .menuBarAgentPositionsDidChange)
                .receive(on: DispatchQueue.main)
                .sink { [weak self] _ in
                    guard let self else { return }
                    rebuildViews()
                }
                .store(in: &subscriptions)

            // Moving the window between screens fires only
            // NSWindow.didChangeScreenNotification, not the screen-parameters one.
            NotificationCenter.default
                .publisher(for: NSWindow.didChangeScreenNotification)
                .receive(on: DispatchQueue.main)
                .sink { [weak self] notification in
                    guard let self,
                          let notifyingWindow = notification.object as? NSWindow,
                          notifyingWindow === self.window
                    else { return }
                    updateBadgeForScreenChange()
                }
                .store(in: &subscriptions)
        }

        cancellables = subscriptions
    }

    /// Rebuilds the section's arranged views from the fresh identifier list, keyed
    /// by canonical identifier: macOS 27's synthetic window IDs churn per refresh.
    private func refreshArrangedViews(
        for displayedItems: [MenuBarItem],
        runningApplications: [NSRunningApplication]
    ) {
        guard let appState else { return }
        let itemIdentifiers = displayedItems.map(\.uniqueIdentifier)
        let badgeIndex = appState.itemManager.newItemsBadgeIndex(in: section, itemIdentifiers: itemIdentifiers)

        // Index what is on screen first: a staying item keeps its view, its captured
        // image and any running animation. Duplicates resolve to the leftmost view.
        var recyclable = [String: LayoutBarArrangedView]()
        for view in arrangedViews {
            guard case let .item(shown) = view.kind else { continue }
            let identifier = shown.canonicalIdentifier
            if recyclable[identifier] == nil {
                recyclable[identifier] = view
            }
        }
        var newViews = [LayoutBarArrangedView]()
        for item in displayedItems.uniqued(on: \.canonicalIdentifier) {
            // A recycled view is only valid for the same live item: its canonical
            // identifier can survive a refresh that mints a new synthetic window ID.
            if let recycled = recyclable[item.canonicalIdentifier] as? LayoutBarItemView,
               recycled.item.uniqueIdentifier == item.uniqueIdentifier
            {
                recycled.adopt(item: item, appState: appState)
                newViews.append(recycled)
            } else {
                newViews.append(LayoutBarItemView(appState: appState, item: item))
            }
        }

        // A pref-removed governable extra has no live AX element and would silently
        // vanish from the bar, so stand in a placeholder slot to keep it visible.
        if section != .visible {
            let sectionController = appState.menuBarManager.sectionController
            let liveIdentifiers = Set(
                displayedItems.map(\.canonicalIdentifier)
            )
            let placeholders = sectionController.sectionAssignment
                .filter { $0.value == section }
                .keys
                .compactMap { identifier -> LayoutOpaqueSlotDescriptor? in
                    let canonical = MenuBarItemTag.canonicalPersistentIdentifier(identifier)
                    guard !liveIdentifiers.contains(canonical),
                          let title = MenuBarModuleDirectoryProvider.current.governableMenuExtraTitle(
                              forItemIdentifier: canonical
                          )
                    else { return nil }
                    return .governableExtra(
                        menuExtraTitle: title,
                        displayName: LayoutOpaqueSlotDescriptor.governableExtraDisplayName(
                            forMenuExtraTitle: title
                        )
                    )
                }
                .sorted { $0.title < $1.title }
            let assignedHere = sectionController.sectionAssignment.filter { $0.value == section }
            LayoutBarContainer.diagLog.debug(
                "governable placeholders (\(section.logString)): assigned=\(assignedHere.count) " +
                    "live=\(liveIdentifiers.count) placeholders=\(placeholders.count) " +
                    "[\(placeholders.map(\.title).joined(separator: ", "))]"
            )
            for descriptor in placeholders {
                let capturedImage = descriptor.captureTag.flatMap { tag -> NSImage? in
                    appState.imageCache.image(for: tag).map {
                        NSImage(cgImage: $0.cgImage, size: $0.pointSize)
                    }
                }
                let existing = arrangedViews.lazy
                    .compactMap { $0 as? LayoutOpaqueSlotView }
                    .first { $0.descriptor == descriptor }
                // A reused slot takes the current picture, which may be new or gone since it was made.
                existing?.updateIcon(capturedImage: capturedImage, runningApplications: runningApplications)
                newViews.append(existing ?? LayoutOpaqueSlotView(
                    descriptor: descriptor,
                    runningApplications: runningApplications,
                    capturedImage: capturedImage
                ))
            }
        }

        var newlyCreatedBadgeView: LayoutBarNewItemsBadgeView?
        if let badgeIndex {
            let existingBadgeView = arrangedViews.first(where: { $0.isNewItemsBadge })
            let badgeView = existingBadgeView as? LayoutBarNewItemsBadgeView ?? LayoutBarNewItemsBadgeView()
            if existingBadgeView == nil {
                newlyCreatedBadgeView = badgeView
            }
            badgeView.averageColorInfo = MenuBarStyleTint.currentBackground(appState: appState)
            let opaqueIndex = newViews.firstIndex {
                if case .opaqueSlot = $0.kind {
                    return true
                }
                return false
            }
            let adjustedBadgeIndex = if let opaqueIndex, opaqueIndex < badgeIndex {
                badgeIndex + 1
            } else {
                badgeIndex
            }
            let insertionIndex = adjustedBadgeIndex.clamped(to: newViews.startIndex ... newViews.endIndex)
            newViews.insert(badgeView, at: insertionIndex)
        }
        // macOS hides an app as a whole, so an item of a split app can be on
        // the bar or off it whatever its section says. A Visible item that is
        // off the bar is dimmed so Layout does not claim otherwise.
        for view in newViews {
            guard let itemView = view as? LayoutBarItemView else { continue }
            let override = appState.itemManager.appWideOverride(for: itemView.item, menuBarManager: appState.menuBarManager)
            itemView.alphaValue = override?.isOffTheBar == true ? 0.4 : 1
            itemView.appWideOverride = override
        }
        arrangedViews = newViews
        newlyCreatedBadgeView?.animateAppearance()
    }
}
