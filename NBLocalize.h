/* The theme's own text comes from the theme bundle's Localizable.strings,
   not the app's: the theme is loaded into every app. */
#import <Foundation/Foundation.h>

#define NBThemeString(key) \
  [[NSBundle bundleForClass: NSClassFromString(@"NextBSD")] \
    localizedStringForKey: (key) value: @"" table: nil]
