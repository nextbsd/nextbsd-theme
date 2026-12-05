/*
 * Copyright (C) 2026 Joseph Maloney <pkgdemonteam@gmail.com>
 * SPDX-License-Identifier: BSD-2-Clause
 *
 * Readable text where an app chose one colour of a pair and the theme the
 * other (nextbsd/nextbsd#820).
 *
 * An app that paints its own background (a grey console, a lightGray
 * page) but leaves its text in the system's textColor gets Dark's
 * near-white text on it; an app that colours its own text (a log's
 * black, a label's darkGray) but leaves the background to the theme gets
 * that colour on Dark's near-black. libs-gui asks the theme about each
 * such pair it knows (GSTheme's TextReadability methods: the glyphs of
 * text views and cell titles, a text view's insertion point, a button's
 * image), saying which colour came from the theme. Two rules answer:
 *
 *  1. The theme's text on an app's background: textColor and
 *     controlTextColor below 3:1 on it become the theme's dark or light
 *     text (Light's and Dark's textColor), whichever reads better.
 *
 *  2. An app's text on the theme's background: a colour below 3:1 on it
 *     is blended towards the theme's textColor until it reaches 4.5:1, so
 *     a grey meant for Dark is still a lighter grey in Light, and black in
 *     a Dark log turns light.
 *
 * When the app chose both colours, or the theme both, nothing changes;
 * nor when libs-gui doesn't know the background.
 *
 * And a button's image: a single-colour black glyph (all of its opaque
 * pixels near black, its shape in its alpha, as MPlayer's transport
 * buttons and Stepulator's keys) on a background it can't be seen on (a
 * Dark bezel) is drawn in the theme's controlTextColor instead. Colour
 * images, the theme's and libs-gui's own images and anything larger than
 * a glyph are left alone.
 *
 * The thresholds are WCAG's: 3:1 for large text and graphics, 4.5:1 for
 * text.
 */

#import <AppKit/AppKit.h>
#import <GNUstepGUI/GSTheme.h>
#import <objc/runtime.h>
#include <math.h>

@interface NextBSD : GSTheme
@end

/* WCAG relative luminance, or -1 when the colour has no RGB form (a
   pattern) or is mostly transparent. */
static CGFloat
NBLuminance(NSColor *c)
{
  CGFloat v[3];
  int i;

  c = [c colorUsingColorSpaceName: NSCalibratedRGBColorSpace];
  if (c == nil || [c alphaComponent] < 0.5)
    return -1;
  v[0] = [c redComponent];
  v[1] = [c greenComponent];
  v[2] = [c blueComponent];
  for (i = 0; i < 3; i++)
    v[i] = v[i] <= 0.03928 ? v[i] / 12.92 : pow((v[i] + 0.055) / 1.055, 2.4);
  return 0.2126 * v[0] + 0.7152 * v[1] + 0.0722 * v[2];
}

static CGFloat
NBContrast(CGFloat a, CGFloat b)
{
  return a > b ? (a + 0.05) / (b + 0.05) : (b + 0.05) / (a + 0.05);
}

/* The theme's text colour in one of its colour lists (Light's dark text,
   Dark's light text), from the theme bundle. */
static NSColor *
NBListTextColor(NSBundle *bundle, NSString *list)
{
  NSString *path = [bundle pathForResource: list ofType: @"clr"];
  NSColorList *colors;
  NSColor *c;

  if (path == nil)
    return nil;
  colors = [[NSColorList alloc] initWithName: list fromFile: path];
  c = [[colors colorWithKey: @"textColor"]
        colorUsingColorSpaceName: NSCalibratedRGBColorSpace];
  RETAIN(c);
  RELEASE(colors);
  return AUTORELEASE(c);
}

/* An image's single-colour form: its analysis, and the tinted copy last
   made, with the colour it was made in. */
@interface NBGlyphImage : NSObject
{
@public
  BOOL glyph;
  NSColor *tint;
  NSImage *tinted;
}
@end

@implementation NBGlyphImage
- (void) dealloc
{
  RELEASE(tint);
  RELEASE(tinted);
  [super dealloc];
}
@end

static char nbGlyphKey;

/* A bitmap whose opaque pixels are all near black and whose shape is in
   its alpha: some pixels see-through, some opaque. */
static BOOL
NBIsBlackGlyphRep(NSBitmapImageRep *rep)
{
  NSInteger w = [rep pixelsWide], h = [rep pixelsHigh], x, y;
  NSInteger opaque = 0, clear = 0;

  if (![rep hasAlpha] || w < 4 || h < 4 || w > 128 || h > 128)
    return NO;
  for (y = 0; y < h; y++)
    for (x = 0; x < w; x++)
      {
        NSColor *c = [rep colorAtX: x y: y];
        CGFloat a;

        if (c == nil)
          return NO;
        a = [c alphaComponent];
        if (a < 0.05)
          {
            clear++;
            continue;
          }
        if (a >= 0.2)
          {
            /* Near black where it's solid; its anti-aliased edges may
               be a lighter grey, but never light. */
            c = [c colorUsingColorSpaceName: NSCalibratedRGBColorSpace];
            if (c == nil
                || MAX([c redComponent], MAX([c greenComponent],
                                             [c blueComponent]))
                   > (a >= 0.8 ? 0.35 : 0.6))
              return NO;
            opaque++;
          }
      }
  return opaque > 0 && clear >= (w * h) / 10;
}

/* Every representation a black glyph bitmap (a vector or cached one
   can't be looked at, and isn't one). */
static BOOL
NBIsBlackGlyph(NSImage *image)
{
  NSArray *reps = [image representations];
  NSEnumerator *e = [reps objectEnumerator];
  NSImageRep *rep;
  NSSize size = [image size];

  if ([reps count] == 0 || size.width > 64 || size.height > 64)
    return NO;
  while ((rep = [e nextObject]) != nil)
    {
      if (![rep isKindOfClass: [NSBitmapImageRep class]]
          || !NBIsBlackGlyphRep((NSBitmapImageRep *)rep))
        return NO;
    }
  return YES;
}

/* The glyph in colour: each representation's alpha, filled with it. */
static NSImage *
NBTintedGlyph(NSImage *image, NSColor *color)
{
  NSImage *tinted = [[NSImage alloc] initWithSize: [image size]];
  NSEnumerator *e = [[image representations] objectEnumerator];
  NSBitmapImageRep *rep;
  CGFloat r, g, b;

  color = [color colorUsingColorSpaceName: NSCalibratedRGBColorSpace];
  r = [color redComponent];
  g = [color greenComponent];
  b = [color blueComponent];
  while ((rep = [e nextObject]) != nil)
    {
      NSInteger w = [rep pixelsWide], h = [rep pixelsHigh], x, y;
      NSBitmapImageRep *out;
      unsigned char *data;
      NSInteger row;

      out = [[NSBitmapImageRep alloc]
              initWithBitmapDataPlanes: NULL
                            pixelsWide: w
                            pixelsHigh: h
                         bitsPerSample: 8
                       samplesPerPixel: 4
                              hasAlpha: YES
                              isPlanar: NO
                        colorSpaceName: NSCalibratedRGBColorSpace
                           bytesPerRow: w * 4
                          bitsPerPixel: 32];
      data = [out bitmapData];
      row = [out bytesPerRow];
      for (y = 0; y < h; y++)
        for (x = 0; x < w; x++)
          {
            CGFloat a = [[rep colorAtX: x y: y] alphaComponent];
            unsigned char *p = data + y * row + x * 4;

            /* Premultiplied, as libs-gui's bitmaps are. */
            p[0] = (unsigned char)lrint(r * a * 255);
            p[1] = (unsigned char)lrint(g * a * 255);
            p[2] = (unsigned char)lrint(b * a * 255);
            p[3] = (unsigned char)lrint(a * 255);
          }
      [out setSize: [rep size]];
      [tinted addRepresentation: out];
      RELEASE(out);
    }
  return AUTORELEASE(tinted);
}

@implementation NextBSD (Readability)

- (NSColor *) readableTextColor: (NSColor *)textColor
                  forBackground: (NSColor *)backgroundColor
                  textFromTheme: (BOOL)textFromTheme
            backgroundFromTheme: (BOOL)backgroundFromTheme
{
  CGFloat bg, fg;

  /* Both the app's, or both the theme's: as they are. */
  if (textFromTheme == backgroundFromTheme)
    return textColor;
  bg = NBLuminance(backgroundColor);
  fg = NBLuminance(textColor);
  if (bg < 0 || fg < 0 || NBContrast(bg, fg) >= 3.0)
    return textColor;

  if (textFromTheme)
    {
      /* Rule 1: the theme's text on the app's background. */
      static NSColor *dark = nil, *light = nil;
      NSString *name = [textColor colorNameComponent];

      if (!([name isEqual: @"textColor"] || [name isEqual: @"controlTextColor"]))
        return textColor;
      if (dark == nil)
        {
          dark = RETAIN(NBListTextColor([self bundle], @"ThemeColorsLight"));
          light = RETAIN(NBListTextColor([self bundle], @"ThemeColors"));
          if (dark == nil || light == nil)
            {
              ASSIGN(dark, [NSColor colorWithCalibratedRed: 0x1d/255.0
                                                     green: 0x1f/255.0
                                                      blue: 0x24/255.0
                                                     alpha: 1]);
              ASSIGN(light, [NSColor colorWithCalibratedWhite: 0.93 alpha: 1]);
            }
        }
      return NBContrast(bg, NBLuminance(dark)) >= NBContrast(bg, NBLuminance(light))
        ? dark : light;
    }
  else
    {
      /* Rule 2: the app's text on the theme's background. */
      NSColor *theme = [[NSColor textColor]
                         colorUsingColorSpaceName: NSCalibratedRGBColorSpace];
      NSColor *mine = [textColor colorUsingColorSpaceName:
                                   NSCalibratedRGBColorSpace];
      int step;

      for (step = 1; step < 4; step++)
        {
          NSColor *mix = [mine blendedColorWithFraction: step * 0.25
                                                ofColor: theme];

          if (mix != nil && NBContrast(bg, NBLuminance(mix)) >= 4.5)
            return mix;
        }
      return theme != nil ? theme : textColor;
    }
}

- (NSImage *) readableImage: (NSImage *)image
              forBackground: (NSColor *)backgroundColor
        backgroundFromTheme: (BOOL)backgroundFromTheme
{
  NBGlyphImage *info;
  NSString *name;
  NSColor *tint;
  CGFloat bg;

  /* Only where black doesn't show: a Dark bezel or window. */
  bg = NBLuminance(backgroundColor);
  if (image == nil || bg < 0 || NBContrast(bg, 0) >= 3.0)
    return image;

  info = objc_getAssociatedObject(image, &nbGlyphKey);
  if (info == nil)
    {
      info = AUTORELEASE([NBGlyphImage new]);
      name = [image name];
      /* Not the theme's or libs-gui's own images (checkboxes, radios,
         arrows): they are drawn for this theme already. */
      info->glyph = !([name isEqual: @"NSApplicationIcon"]
                      || (name != nil
                          && ([[self bundle] pathForImageResource: name] != nil
                              || [[NSBundle bundleForClass: [NSImage class]]
                                   pathForImageResource: name] != nil)))
        && NBIsBlackGlyph(image);
      objc_setAssociatedObject(image, &nbGlyphKey, info,
                               OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
  if (!info->glyph)
    return image;

  tint = [[NSColor controlTextColor]
           colorUsingColorSpaceName: NSCalibratedRGBColorSpace];
  if (tint == nil)
    return image;
  if (info->tinted == nil || ![info->tint isEqual: tint])
    {
      ASSIGN(info->tint, tint);
      ASSIGN(info->tinted, NBTintedGlyph(image, tint));
    }
  return info->tinted;
}

@end
