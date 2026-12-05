/*
 * Copyright (C) 2026 Joseph Maloney <pkgdemonteam@gmail.com>
 * SPDX-License-Identifier: BSD-2-Clause
 *
 * Readable text where an app sets one colour and the theme the other
 * (nextbsd/nextbsd#820).
 *
 * An app that paints its own background (a yellow sticky note, a white
 * chat log) but leaves the text in the system's textColor gets the
 * theme's text colour on its own background: white on yellow in Dark.
 * And an app that sets its own text colour on a label but leaves the
 * background to the theme gets, say, its pale grey on Light's near-white
 * window. Two rules, applied while text draws:
 *
 *  1. System text on an app's background. While a text view or a text
 *     field draws, the background it draws on is found: the first of the
 *     view, its superviews and its window that paints one (a text view,
 *     clip view, scroll view or text field that draws its background, a
 *     custom box's fill, an app's own view with a -backgroundColor, the
 *     window's colour). If that is the app's own colour, not one of the
 *     theme's System colours, the theme's textColor and controlTextColor
 *     resolve, for that drawing only, to whichever of the theme's dark or
 *     light text reads better on it, when they'd fall below a 3:1
 *     contrast. Text an app coloured itself is left alone.
 *
 *  2. An app's text on the theme's background. Text an app coloured
 *     itself (a log's black, a label's grey) in a text view or a label
 *     that draws on the theme's own background (a System colour, or the
 *     window's) is blended towards the theme's textColor until it reaches
 *     4.5:1, when it falls below 3:1: a grey meant for Dark is still a
 *     lighter grey in Light, and black in a Dark text view turns light.
 *     Only the glyphs: libs-gui's concrete colours' -set is wrapped, and
 *     acts only inside NSLayoutManager's glyph drawing.
 *
 * Both hook libs-gui as the default-button wrapper in NextBSD.m does:
 * each wrapper calls the method it replaced.
 */

#import <AppKit/AppKit.h>
#import <objc/runtime.h>

static BOOL nbReadable = NO;

/* The background the current text is drawn on, while a hooked draw runs
   (drawing is on the main thread). nil: none found, or the theme's. */
static NSColor *nbDrawBackground = nil;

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

static BOOL
NBIsSystemColor(NSColor *c)
{
  return [[c colorSpaceName] isEqual: NSNamedColorSpace]
    && [[c catalogNameComponent] isEqual: @"System"];
}

/* The colour a view's text is drawn on: the first view up from it (and
   then its window) that paints a background. May be a System colour. */
static NSColor *
NBBackgroundBehind(NSView *view)
{
  static Class appKitTextView, clipView, scrollView, textField, box;
  NSBundle *appKit = [NSBundle bundleForClass: [NSView class]];
  NSView *v;

  if (box == nil)
    {
      appKitTextView = [NSTextView class];
      clipView = [NSClipView class];
      scrollView = [NSScrollView class];
      textField = [NSTextField class];
      box = [NSBox class];
    }
  for (v = view; v != nil; v = [v superview])
    {
      if ([v isKindOfClass: appKitTextView]
          || [v isKindOfClass: clipView]
          || [v isKindOfClass: scrollView]
          || [v isKindOfClass: textField])
        {
          if ([(id)v drawsBackground])
            return [(id)v backgroundColor];
        }
      else if ([v isKindOfClass: box])
        {
          if ([(NSBox *)v boxType] == NSBoxCustom
              && ![(NSBox *)v isTransparent])
            return [(NSBox *)v fillColor];
        }
      else if ([NSBundle bundleForClass: [v class]] != appKit
               && [v respondsToSelector: @selector(backgroundColor)])
        {
          /* An app's own view with a background colour (Stickies'
             StickyNoteView): what it paints, when it's opaque. */
          id c = [(id)v backgroundColor];

          if ([c isKindOfClass: [NSColor class]] && NBLuminance(c) >= 0)
            return c;
        }
    }
  return [[view window] backgroundColor];
}

/* Rule 1: GSNamedColor's resolution, for the System text colours, while
   text draws on an app's own background. */
typedef NSColor *(*NBResolveIMP)(id, SEL, NSString *, NSDictionary *);
static NBResolveIMP namedResolve = NULL;

static NSColor *
NBNamedColorResolve(id color, SEL cmd, NSString *space, NSDictionary *device)
{
  NSColor *real = namedResolve(color, cmd, space, device);
  NSString *name;
  CGFloat bg, fg, dark, light;
  NSColor *pick;

  if (!nbReadable || nbDrawBackground == nil || real == nil)
    return real;
  name = [color colorNameComponent];
  if (!([name isEqual: @"textColor"] || [name isEqual: @"controlTextColor"])
      || ![[color catalogNameComponent] isEqual: @"System"])
    return real;
  bg = NBLuminance(nbDrawBackground);
  fg = NBLuminance(real);
  if (bg < 0 || fg < 0 || NBContrast(bg, fg) >= 3.0)
    return real;
  /* The theme's two text colours (ThemeColorsLight / ThemeColors). */
  dark = NBContrast(bg, NBLuminance([NSColor colorWithCalibratedRed: 0x1d/255.0
                                       green: 0x1f/255.0 blue: 0x24/255.0 alpha: 1]));
  light = NBContrast(bg, NBLuminance([NSColor colorWithCalibratedWhite: 0.93
                                                                 alpha: 1]));
  pick = dark >= light
    ? [NSColor colorWithCalibratedRed: 0x1d/255.0 green: 0x1f/255.0
                                 blue: 0x24/255.0 alpha: 1]
    : [NSColor colorWithCalibratedWhite: 0.93 alpha: 1];
  return [pick colorUsingColorSpaceName: space device: device];
}

/* An explicit background behind the drawing, or nil for the theme's. */
static NSColor *
NBAppBackground(NSView *view)
{
  NSColor *c = NBBackgroundBehind(view);

  if (c == nil || NBIsSystemColor(c) || NBLuminance(c) < 0)
    return nil;
  return c;
}

/* The theme's background behind a drawing (rule 2): a System colour, or
   the window's colour when nothing in between paints one. */
static NSColor *
NBThemeBackground(NSView *view)
{
  NSColor *c = NBBackgroundBehind(view);

  if (c == nil)
    c = [NSColor windowBackgroundColor];
  return NBIsSystemColor(c) ? c : nil;
}

/* Rule 2's background, set while a text view or a label draws, and
   whether its glyphs are being drawn now (only glyphs are adjusted, not
   the background or the selection under them). */
static NSColor *nbThemeBackground = nil;
static BOOL nbDrawingGlyphs = NO;

typedef void (*NBDrawRectIMP)(id, SEL, NSRect);
static NBDrawRectIMP textViewDrawRect = NULL;

static void
NBTextViewDrawRect(id view, SEL cmd, NSRect rect)
{
  NSColor *saved = nbDrawBackground, *savedTheme = nbThemeBackground;

  if (nbReadable)
    {
      nbDrawBackground = NBAppBackground(view);
      nbThemeBackground = nbDrawBackground == nil ? NBThemeBackground(view)
                                                  : nil;
    }
  textViewDrawRect(view, cmd, rect);
  nbDrawBackground = saved;
  nbThemeBackground = savedTheme;
}

typedef void (*NBDrawPointIMP)(id, SEL, NSRect, NSColor *, BOOL);
static NBDrawPointIMP textViewDrawPoint = NULL;

static void
NBTextViewDrawInsertionPoint(id view, SEL cmd, NSRect rect, NSColor *color,
                             BOOL flag)
{
  NSColor *saved = nbDrawBackground;

  if (nbReadable)
    nbDrawBackground = NBAppBackground(view);
  textViewDrawPoint(view, cmd, rect, color, flag);
  nbDrawBackground = saved;
}

typedef void (*NBDrawCellIMP)(id, SEL, NSRect, NSView *);
static NBDrawCellIMP cellDrawInterior = NULL;

static void
NBTextFieldCellDrawInterior(id cell, SEL cmd, NSRect frame, NSView *view)
{
  NSColor *saved = nbDrawBackground, *savedTheme = nbThemeBackground;

  if (nbReadable)
    {
      NSColor *c = [cell drawsBackground] ? [cell backgroundColor]
                                          : NBBackgroundBehind(view);

      if (c == nil)
        c = [NSColor windowBackgroundColor];
      if (!NBIsSystemColor(c) && NBLuminance(c) >= 0)
        {
          nbDrawBackground = c;
          nbThemeBackground = nil;
        }
      else
        {
          nbDrawBackground = nil;
          /* Only labels, fields and box titles: a table's cells draw
             on rows the table colours itself. */
          nbThemeBackground = (([view isKindOfClass: [NSTextField class]]
                                || [view isKindOfClass: [NSBox class]])
                               && NBIsSystemColor(c)) ? c : nil;
        }
    }
  cellDrawInterior(cell, cmd, frame, view);
  nbDrawBackground = saved;
  nbThemeBackground = savedTheme;
}

typedef void (*NBDrawGlyphsIMP)(id, SEL, NSRange, NSPoint);
static NBDrawGlyphsIMP drawGlyphs = NULL;

static void
NBDrawGlyphs(id lm, SEL cmd, NSRange range, NSPoint origin)
{
  BOOL saved = nbDrawingGlyphs;

  nbDrawingGlyphs = YES;
  drawGlyphs(lm, cmd, range, origin);
  nbDrawingGlyphs = saved;
}

/* Rule 2: an app's own colour, set for glyphs on the theme's background.
   GSWhiteColor and GSRGBColor (libs-gui's concrete colours) each get a
   wrapper; a System colour resolves to one of them, and reads already. */
typedef void (*NBSetIMP)(id, SEL);
static NBSetIMP whiteSet = NULL, rgbSet = NULL;

static NSColor *
NBReadableOnTheme(NSColor *c, NSColor *background)
{
  NSColor *theme;
  CGFloat bg, fg;
  int step;

  bg = NBLuminance(background);
  fg = NBLuminance(c);
  if (bg < 0 || fg < 0 || NBContrast(bg, fg) >= 3.0)
    return nil;
  theme = [[NSColor textColor] colorUsingColorSpaceName:
                                 NSCalibratedRGBColorSpace];
  for (step = 1; step <= 4; step++)
    {
      NSColor *mix = [[c colorUsingColorSpaceName: NSCalibratedRGBColorSpace]
                       blendedColorWithFraction: step * 0.25 ofColor: theme];

      if (mix != nil && NBContrast(bg, NBLuminance(mix)) >= 4.5)
        return mix;
    }
  return theme;
}

static void
NBSetReadable(id color, SEL cmd, NBSetIMP original)
{
  NSColor *better;

  if (nbReadable && nbDrawingGlyphs && nbThemeBackground != nil)
    {
      /* Only for this one call: the replacement's own -set comes back
         here and passes. */
      NSColor *bg = nbThemeBackground;

      nbThemeBackground = nil;
      better = NBReadableOnTheme(color, bg);
      if (better != nil)
        {
          [better set];
          nbThemeBackground = bg;
          return;
        }
      nbThemeBackground = bg;
    }
  original(color, cmd);
}

static void
NBWhiteSet(id color, SEL cmd)
{
  NBSetReadable(color, cmd, whiteSet);
}

static void
NBRGBSet(id color, SEL cmd)
{
  NBSetReadable(color, cmd, rgbSet);
}

static IMP
NBReplace(Class cls, SEL sel, IMP imp)
{
  Method m = cls != Nil ? class_getInstanceMethod(cls, sel) : NULL;

  return m != NULL ? method_setImplementation(m, imp) : NULL;
}

void
NBInstallReadability(void)
{
  if (namedResolve == NULL)
    {
      namedResolve = (NBResolveIMP)
        NBReplace(NSClassFromString(@"GSNamedColor"),
                  @selector(colorUsingColorSpaceName:device:),
                  (IMP)NBNamedColorResolve);
      textViewDrawRect = (NBDrawRectIMP)
        NBReplace([NSTextView class], @selector(drawRect:),
                  (IMP)NBTextViewDrawRect);
      textViewDrawPoint = (NBDrawPointIMP)
        NBReplace([NSTextView class],
                  @selector(drawInsertionPointInRect:color:turnedOn:),
                  (IMP)NBTextViewDrawInsertionPoint);
      cellDrawInterior = (NBDrawCellIMP)
        NBReplace([NSTextFieldCell class],
                  @selector(drawInteriorWithFrame:inView:),
                  (IMP)NBTextFieldCellDrawInterior);
      drawGlyphs = (NBDrawGlyphsIMP)
        NBReplace([NSLayoutManager class],
                  @selector(drawGlyphsForGlyphRange:atPoint:),
                  (IMP)NBDrawGlyphs);
      whiteSet = (NBSetIMP)
        NBReplace(NSClassFromString(@"GSWhiteColor"), @selector(set),
                  (IMP)NBWhiteSet);
      rgbSet = (NBSetIMP)
        NBReplace(NSClassFromString(@"GSRGBColor"), @selector(set),
                  (IMP)NBRGBSet);
    }
  nbReadable = (namedResolve != NULL && textViewDrawRect != NULL
                && cellDrawInterior != NULL && drawGlyphs != NULL
                && whiteSet != NULL && rgbSet != NULL);
}

void
NBRemoveReadability(void)
{
  nbReadable = NO;
}
