//
//  Thaw-Bridging-Header.h
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3
//
//  Objective-C declarations exposed to Swift in the Thaw app target.

#import <Foundation/Foundation.h>

typedef struct CAColorMatrix {
    float values[20];
} CAColorMatrix;

@interface NSValue (ThawColorMatrix)
+ (NSValue *)valueWithCAColorMatrix:(CAColorMatrix)matrix;
@end

/// Core Animation's color matrix has four rows of RGBA coefficients plus a bias.
static inline NSValue * _Nullable ThawDarkMenuBarTintMatrix(float red, float green, float blue) {
    if (![NSValue respondsToSelector:@selector(valueWithCAColorMatrix:)]) {
        return nil;
    }
    // Include the dark wallpaper halo around status items, but fade out before the lighter icons.
    CAColorMatrix matrix = {{
          0,   0,   0, 0, red,
          0,   0,   0, 0, green,
          0,   0,   0, 0, blue,
        -12, -12, -12, 0, 4.4f,
    }};
    return [NSValue valueWithCAColorMatrix:matrix];
}
