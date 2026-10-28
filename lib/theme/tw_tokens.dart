// Mix replicas of the Tailwind tokens in tilly/tokens/namespaces/*.luau.
// Token names match the Luau keys. Roblox enums are mapped to their closest
// Flutter equivalents, and Roblox "transparency" is converted to alpha.
import 'package:flutter/material.dart';
import 'package:mix/mix.dart';

/// Token for values Mix has no built-in reference type for (enums, curves,
/// bools, ints). Read these with `token.resolve(context)`, not `token()`.
class TwToken<T> extends MixToken<T> {
  const TwToken(super.name);
}

/// Roblox `UIFlexMode` (used by flex-mode, grow, shrink), which has no single Flutter equivalent.
enum TwFlexFit { none, fill, grow, shrink }

// ---------------------------------------------------------------------------
// Spacing / sizing
// ---------------------------------------------------------------------------

/// `spacing` is the base unit (4). Tailwind's `p-4` etc. are multiples of it,
/// so the common scale is also exposed: `TwSpacing.s4` == 4 * 4 = 16.
abstract final class TwSpacing {
  static const base = SpaceToken('spacing');
  static const px = SpaceToken('spacing-px');
  static const s0 = SpaceToken('spacing-0');
  static const s0_5 = SpaceToken('spacing-0.5');
  static const s1 = SpaceToken('spacing-1');
  static const s1_5 = SpaceToken('spacing-1.5');
  static const s2 = SpaceToken('spacing-2');
  static const s2_5 = SpaceToken('spacing-2.5');
  static const s3 = SpaceToken('spacing-3');
  static const s3_5 = SpaceToken('spacing-3.5');
  static const s4 = SpaceToken('spacing-4');
  static const s5 = SpaceToken('spacing-5');
  static const s6 = SpaceToken('spacing-6');
  static const s7 = SpaceToken('spacing-7');
  static const s8 = SpaceToken('spacing-8');
  static const s9 = SpaceToken('spacing-9');
  static const s10 = SpaceToken('spacing-10');
  static const s11 = SpaceToken('spacing-11');
  static const s12 = SpaceToken('spacing-12');
  static const s14 = SpaceToken('spacing-14');
  static const s16 = SpaceToken('spacing-16');
  static const s20 = SpaceToken('spacing-20');
  static const s24 = SpaceToken('spacing-24');
  static const s28 = SpaceToken('spacing-28');
  static const s32 = SpaceToken('spacing-32');
  static const s36 = SpaceToken('spacing-36');
  static const s40 = SpaceToken('spacing-40');
  static const s44 = SpaceToken('spacing-44');
  static const s48 = SpaceToken('spacing-48');
  static const s52 = SpaceToken('spacing-52');
  static const s56 = SpaceToken('spacing-56');
  static const s60 = SpaceToken('spacing-60');
  static const s64 = SpaceToken('spacing-64');
  static const s72 = SpaceToken('spacing-72');
  static const s80 = SpaceToken('spacing-80');
  static const s96 = SpaceToken('spacing-96');
}

const double _spacingUnit = 4;

final Map<SpaceToken, double> twSpaces = {
  TwSpacing.base: _spacingUnit,
  TwSpacing.px: 1,
  TwSpacing.s0: 0,
  TwSpacing.s0_5: 0.5 * _spacingUnit,
  TwSpacing.s1: 1 * _spacingUnit,
  TwSpacing.s1_5: 1.5 * _spacingUnit,
  TwSpacing.s2: 2 * _spacingUnit,
  TwSpacing.s2_5: 2.5 * _spacingUnit,
  TwSpacing.s3: 3 * _spacingUnit,
  TwSpacing.s3_5: 3.5 * _spacingUnit,
  TwSpacing.s4: 4 * _spacingUnit,
  TwSpacing.s5: 5 * _spacingUnit,
  TwSpacing.s6: 6 * _spacingUnit,
  TwSpacing.s7: 7 * _spacingUnit,
  TwSpacing.s8: 8 * _spacingUnit,
  TwSpacing.s9: 9 * _spacingUnit,
  TwSpacing.s10: 10 * _spacingUnit,
  TwSpacing.s11: 11 * _spacingUnit,
  TwSpacing.s12: 12 * _spacingUnit,
  TwSpacing.s14: 14 * _spacingUnit,
  TwSpacing.s16: 16 * _spacingUnit,
  TwSpacing.s20: 20 * _spacingUnit,
  TwSpacing.s24: 24 * _spacingUnit,
  TwSpacing.s28: 28 * _spacingUnit,
  TwSpacing.s32: 32 * _spacingUnit,
  TwSpacing.s36: 36 * _spacingUnit,
  TwSpacing.s40: 40 * _spacingUnit,
  TwSpacing.s44: 44 * _spacingUnit,
  TwSpacing.s48: 48 * _spacingUnit,
  TwSpacing.s52: 52 * _spacingUnit,
  TwSpacing.s56: 56 * _spacingUnit,
  TwSpacing.s60: 60 * _spacingUnit,
  TwSpacing.s64: 64 * _spacingUnit,
  TwSpacing.s72: 72 * _spacingUnit,
  TwSpacing.s80: 80 * _spacingUnit,
  TwSpacing.s96: 96 * _spacingUnit,
};

abstract final class TwContainer {
  static const xs3 = DoubleToken('container-3xs');
  static const xs2 = DoubleToken('container-2xs');
  static const xs = DoubleToken('container-xs');
  static const sm = DoubleToken('container-sm');
  static const md = DoubleToken('container-md');
  static const lg = DoubleToken('container-lg');
  static const xl = DoubleToken('container-xl');
  static const xl2 = DoubleToken('container-2xl');
  static const xl3 = DoubleToken('container-3xl');
  static const xl4 = DoubleToken('container-4xl');
  static const xl5 = DoubleToken('container-5xl');
  static const xl6 = DoubleToken('container-6xl');
  static const xl7 = DoubleToken('container-7xl');
}

abstract final class TwBreakpoint {
  static const sm = BreakpointToken('breakpoint-sm');
  static const md = BreakpointToken('breakpoint-md');
  static const lg = BreakpointToken('breakpoint-lg');
  static const xl = BreakpointToken('breakpoint-xl');
  static const xl2 = BreakpointToken('breakpoint-2xl');
}

abstract final class TwAspect {
  static const base = DoubleToken('aspect');
  static const video = DoubleToken('aspect-video');
  static const square = DoubleToken('aspect-square');
}

// ---------------------------------------------------------------------------
// Borders / radius / shadows
// ---------------------------------------------------------------------------

abstract final class TwBorder {
  static const base = DoubleToken('border');
  static const defaultWidth = DoubleToken('border-default');
}

abstract final class TwRadius {
  static const none = RadiusToken('radius-none');
  static const xs = RadiusToken('radius-xs');
  static const sm = RadiusToken('radius-sm');
  static const md = RadiusToken('radius-md');
  static const lg = RadiusToken('radius-lg');
  static const xl = RadiusToken('radius-xl');
  static const xl2 = RadiusToken('radius-2xl');
  static const xl3 = RadiusToken('radius-3xl');
  static const xl4 = RadiusToken('radius-4xl');
  static const full = RadiusToken('radius-full');
}

abstract final class TwShadow {
  static const xs2 = BoxShadowToken('shadow-2xs');
  static const xs = BoxShadowToken('shadow-xs');
  static const sm = BoxShadowToken('shadow-sm');
  static const md = BoxShadowToken('shadow-md');
  static const lg = BoxShadowToken('shadow-lg');
  static const xl = BoxShadowToken('shadow-xl');
  static const xl2 = BoxShadowToken('shadow-2xl');
}

/// Flutter's [BoxShadow] has no `inset`; these hold the values for use with
/// an inner-shadow painter. Applied as-is they render as outer shadows.
abstract final class TwInsetShadow {
  static const xs2 = BoxShadowToken('inset-shadow-2xs');
  static const xs = BoxShadowToken('inset-shadow-xs');
  static const sm = BoxShadowToken('inset-shadow-sm');
}

abstract final class TwTextShadow {
  static const xs2 = ShadowToken('text-shadow-2xs');
  static const xs = ShadowToken('text-shadow-xs');
  static const sm = ShadowToken('text-shadow-sm');
  static const md = ShadowToken('text-shadow-md');
  static const lg = ShadowToken('text-shadow-lg');
}

/// Roblox transparency (0 = opaque) -> black with the equivalent alpha.
Color _black(double transparency) =>
    Colors.black.withValues(alpha: 1 - transparency);

BoxShadow _box(double y, double blur, double spread, double transparency) =>
    BoxShadow(
      offset: Offset(0, y),
      blurRadius: blur,
      spreadRadius: spread,
      color: _black(transparency),
    );

Shadow _text(double y, double blur, double transparency) =>
    Shadow(offset: Offset(0, y), blurRadius: blur, color: _black(transparency));

final Map<RadiusToken, Radius> twRadii = {
  TwRadius.none: Radius.zero,
  TwRadius.xs: const Radius.circular(2),
  TwRadius.sm: const Radius.circular(4),
  TwRadius.md: const Radius.circular(6),
  TwRadius.lg: const Radius.circular(8),
  TwRadius.xl: const Radius.circular(12),
  TwRadius.xl2: const Radius.circular(16),
  TwRadius.xl3: const Radius.circular(24),
  TwRadius.xl4: const Radius.circular(32),
  TwRadius.full: const Radius.circular(10000),
};

final Map<BoxShadowToken, List<BoxShadow>> twBoxShadows = {
  TwShadow.xs2: [_box(1, 0, 0, 0.95)],
  TwShadow.xs: [_box(1, 2, 0, 0.95)],
  TwShadow.sm: [_box(1, 3, 0, 0.9), _box(1, 2, -1, 0.9)],
  TwShadow.md: [_box(4, 6, -1, 0.9), _box(2, 4, -2, 0.9)],
  TwShadow.lg: [_box(10, 15, -3, 0.9), _box(4, 6, -4, 0.9)],
  TwShadow.xl: [_box(20, 25, -5, 0.9), _box(8, 10, -6, 0.9)],
  TwShadow.xl2: [_box(25, 50, -12, 0.75)],
  TwInsetShadow.xs2: [_box(1, 0, 0, 0.95)],
  TwInsetShadow.xs: [_box(1, 1, 0, 0.95)],
  TwInsetShadow.sm: [_box(2, 4, 0, 0.95)],
};

final Map<ShadowToken, List<Shadow>> twTextShadows = {
  TwTextShadow.xs2: [_text(1, 0, 0.85)],
  TwTextShadow.xs: [_text(1, 1, 0.8)],
  TwTextShadow.sm: [_text(1, 0, 0.925), _text(1, 1, 0.925), _text(2, 2, 0.925)],
  TwTextShadow.md: [_text(1, 1, 0.9), _text(1, 2, 0.9), _text(2, 4, 0.9)],
  TwTextShadow.lg: [_text(1, 2, 0.9), _text(3, 2, 0.9), _text(4, 8, 0.9)],
};

// ---------------------------------------------------------------------------
// Typography
// ---------------------------------------------------------------------------

/// `text-*` sizes, each paired with its `--line-height`.
abstract final class TwText {
  static const xs = TextStyleToken('text-xs');
  static const sm = TextStyleToken('text-sm');
  static const base = TextStyleToken('text-base');
  static const lg = TextStyleToken('text-lg');
  static const xl = TextStyleToken('text-xl');
  static const xl2 = TextStyleToken('text-2xl');
  static const xl3 = TextStyleToken('text-3xl');
  static const xl4 = TextStyleToken('text-4xl');
  static const xl5 = TextStyleToken('text-5xl');
  static const xl6 = TextStyleToken('text-6xl');
  static const xl7 = TextStyleToken('text-7xl');
  static const xl8 = TextStyleToken('text-8xl');
  static const xl9 = TextStyleToken('text-9xl');
}

/// Font families. The Luau values are Roblox asset ids, so these use
/// platform families with fallbacks instead.
abstract final class TwFont {
  static const sans = TextStyleToken('font-sans');
  static const serif = TextStyleToken('font-serif');
  static const mono = TextStyleToken('font-mono');
}

abstract final class TwFontWeight {
  static const thin = FontWeightToken('font-weight-thin');
  static const extralight = FontWeightToken('font-weight-extralight');
  static const light = FontWeightToken('font-weight-light');
  static const normal = FontWeightToken('font-weight-normal');
  static const medium = FontWeightToken('font-weight-medium');
  static const semibold = FontWeightToken('font-weight-semibold');
  static const bold = FontWeightToken('font-weight-bold');
  static const extrabold = FontWeightToken('font-weight-extrabold');
  static const black = FontWeightToken('font-weight-black');
}

/// Line-height multipliers (`TextStyle.height`).
abstract final class TwLeading {
  static const none = DoubleToken('leading-none');
  static const tight = DoubleToken('leading-tight');
  static const snug = DoubleToken('leading-snug');
  static const normal = DoubleToken('leading-normal');
  static const relaxed = DoubleToken('leading-relaxed');
  static const loose = DoubleToken('leading-loose');
}

abstract final class TwAlign {
  static const top = TwToken<TextAlignVertical>('align-top');
  static const middle = TwToken<TextAlignVertical>('align-middle');
  static const bottom = TwToken<TextAlignVertical>('align-bottom');
}

abstract final class TwTextAlign {
  static const left = TwToken<TextAlign>('text-align-left');
  static const center = TwToken<TextAlign>('text-align-center');
  static const right = TwToken<TextAlign>('text-align-right');
  static const start = TwToken<TextAlign>('text-align-start');
  static const end = TwToken<TextAlign>('text-align-end');
}

abstract final class TwTextTruncate {
  static const defaultValue = TwToken<TextOverflow>('text-truncate-default');
  static const ellipsis = TwToken<TextOverflow>('text-truncate-ellipsis');
  static const clip = TwToken<TextOverflow>('text-truncate-clip');
}

abstract final class TwTextWrapped {
  static const wrap = TwToken<bool>('text-wrapped-wrap');
  static const nowrap = TwToken<bool>('text-wrapped-nowrap');
}

abstract final class TwWhitespace {
  static const nowrap = TwToken<bool>('whitespace-nowrap');
  static const normal = TwToken<bool>('whitespace-normal');
}

TextStyle _size(double size, double lineHeight) =>
    TextStyle(fontSize: size, height: lineHeight);

final Map<TextStyleToken, TextStyle> twTextStyles = {
  TwText.xs: _size(12, 16 / 12),
  TwText.sm: _size(14, 20 / 14),
  TwText.base: _size(16, 24 / 16),
  TwText.lg: _size(18, 28 / 18),
  TwText.xl: _size(20, 28 / 20),
  TwText.xl2: _size(24, 32 / 24),
  TwText.xl3: _size(30, 36 / 30),
  TwText.xl4: _size(36, 40 / 36),
  TwText.xl5: _size(48, 1),
  TwText.xl6: _size(60, 1),
  TwText.xl7: _size(72, 1),
  TwText.xl8: _size(96, 1),
  TwText.xl9: _size(128, 1),
  TwFont.sans: const TextStyle(
    fontFamily: 'sans-serif',
    fontFamilyFallback: ['.AppleSystemUIFont', 'Segoe UI', 'Roboto'],
  ),
  TwFont.serif: const TextStyle(
    fontFamily: 'serif',
    fontFamilyFallback: ['Georgia', 'Times New Roman', 'Times'],
  ),
  TwFont.mono: const TextStyle(
    fontFamily: 'monospace',
    fontFamilyFallback: ['SF Mono', 'Menlo', 'Consolas', 'Courier New'],
  ),
};

final Map<FontWeightToken, FontWeight> twFontWeights = {
  TwFontWeight.thin: FontWeight.w100,
  TwFontWeight.extralight: FontWeight.w200,
  TwFontWeight.light: FontWeight.w300,
  TwFontWeight.normal: FontWeight.w400,
  TwFontWeight.medium: FontWeight.w500,
  TwFontWeight.semibold: FontWeight.w600,
  TwFontWeight.bold: FontWeight.w700,
  TwFontWeight.extrabold: FontWeight.w800,
  TwFontWeight.black: FontWeight.w900,
};

// ---------------------------------------------------------------------------
// Layout
// ---------------------------------------------------------------------------

abstract final class TwFillDirection {
  static const defaultValue = TwToken<Axis>('fill-direction-default');
  static const row = TwToken<Axis>('fill-direction-row');
  static const col = TwToken<Axis>('fill-direction-col');
}

abstract final class TwFlexMode {
  static const one = TwToken<TwFlexFit>('flex-mode-1');
  static const auto = TwToken<TwFlexFit>('flex-mode-auto');
  static const initial = TwToken<TwFlexFit>('flex-mode-initial');
  static const none = TwToken<TwFlexFit>('flex-mode-none');
  static const grow = TwToken<TwFlexFit>('grow-default');
  static const shrink = TwToken<TwFlexFit>('shrink-default');
}

abstract final class TwFlexWrap {
  static const wrap = TwToken<bool>('flex-wrap-wrap');
  static const nowrap = TwToken<bool>('flex-wrap-nowrap');
}

/// Roblox `ItemLineAlignment.Automatic` defers to the parent; mapped to
/// [CrossAxisAlignment.start], Flutter's closest neutral default.
abstract final class TwItemAlignment {
  static const auto = TwToken<CrossAxisAlignment>('item-alignment-auto');
  static const start = TwToken<CrossAxisAlignment>('item-alignment-start');
  static const center = TwToken<CrossAxisAlignment>('item-alignment-center');
  static const end = TwToken<CrossAxisAlignment>('item-alignment-end');
  static const stretch = TwToken<CrossAxisAlignment>('item-alignment-stretch');
}

abstract final class TwObject {
  static const cover = TwToken<BoxFit>('object-cover');
  static const contain = TwToken<BoxFit>('object-contain');
  static const fill = TwToken<BoxFit>('object-fill');
}

abstract final class TwOverflow {
  static const hidden = TwToken<Clip>('overflow-hidden');
  static const clip = TwToken<Clip>('overflow-clip');
  static const visible = TwToken<Clip>('overflow-visible');
}

abstract final class TwOrder {
  static const base = TwToken<int>('order');
  static const first = TwToken<int>('order-first');
  static const last = TwToken<int>('order-last');
}

abstract final class TwZ {
  static const base = TwToken<int>('z');
}

// ---------------------------------------------------------------------------
// Visibility / interaction
// ---------------------------------------------------------------------------

abstract final class TwVisibility {
  static const hidden = TwToken<bool>('hidden-default');
  static const visible = TwToken<bool>('visible-default');
}

abstract final class TwPointerEvents {
  static const none = TwToken<bool>('pointer-events-none');
  static const auto = TwToken<bool>('pointer-events-auto');
}

// ---------------------------------------------------------------------------
// Effects / transforms
// ---------------------------------------------------------------------------

/// Unit multipliers: `opacity-50` == 50 * [base], `scale-110` == 110 * [base].
abstract final class TwOpacity {
  static const base = DoubleToken('opacity');
}

abstract final class TwScale {
  static const base = DoubleToken('scale');
  static const none = DoubleToken('scale-none');
}

/// Degrees.
abstract final class TwRotate {
  static const base = DoubleToken('rotate');
  static const none = DoubleToken('rotate-none');
}

final Map<DoubleToken, double> twDoubles = {
  TwContainer.xs3: 256,
  TwContainer.xs2: 288,
  TwContainer.xs: 320,
  TwContainer.sm: 384,
  TwContainer.md: 448,
  TwContainer.lg: 512,
  TwContainer.xl: 576,
  TwContainer.xl2: 672,
  TwContainer.xl3: 768,
  TwContainer.xl4: 896,
  TwContainer.xl5: 1024,
  TwContainer.xl6: 1152,
  TwContainer.xl7: 1280,
  TwAspect.base: 1,
  TwAspect.video: 16 / 9,
  TwAspect.square: 1,
  TwBorder.base: 1,
  TwBorder.defaultWidth: 1,
  TwLeading.none: 1,
  TwLeading.tight: 5 / 4,
  TwLeading.snug: 11 / 8,
  TwLeading.normal: 3 / 2,
  TwLeading.relaxed: 13 / 8,
  TwLeading.loose: 2,
  TwOpacity.base: 1 / 100,
  TwScale.base: 1 / 100,
  TwScale.none: 1,
  TwRotate.base: 1,
  TwRotate.none: 0,
};

final Map<BreakpointToken, Breakpoint> twBreakpoints = {
  TwBreakpoint.sm: const Breakpoint.minWidth(640),
  TwBreakpoint.md: const Breakpoint.minWidth(768),
  TwBreakpoint.lg: const Breakpoint.minWidth(1024),
  TwBreakpoint.xl: const Breakpoint.minWidth(1280),
  TwBreakpoint.xl2: const Breakpoint.minWidth(1536),
};

// ---------------------------------------------------------------------------
// Motion
// ---------------------------------------------------------------------------

/// `duration` / `delay` are 1ms units: `duration-300` == 300 * [base].
abstract final class TwDuration {
  static const base = DurationToken('duration');
  static const defaultValue = DurationToken('duration-default');
}

abstract final class TwDelay {
  static const base = DurationToken('delay');
}

/// Each Luau ease is a Roblox EasingStyle + EasingDirection pair, collapsed
/// here into the matching Flutter [Curve].
abstract final class TwEase {
  static const linear = TwToken<Curve>('ease-linear');
  static const easeIn = TwToken<Curve>('ease-in');
  static const easeOut = TwToken<Curve>('ease-out');
  static const easeInOut = TwToken<Curve>('ease-in-out');
  static const defaultValue = TwToken<Curve>('ease-default');
}

/// Values for tokens without a typed slot on [MixScope]. Durations go here
/// too, since [MixScope] has no `durations:` map.
final Map<MixToken, Object> twMiscTokens = {
  TwDuration.base: const Duration(milliseconds: 1),
  TwDuration.defaultValue: const Duration(milliseconds: 150),
  TwDelay.base: const Duration(milliseconds: 1),
  TwEase.linear: Curves.linear,
  TwEase.easeIn: Curves.easeInSine,
  TwEase.easeOut: Curves.easeOutCubic,
  TwEase.easeInOut: Curves.easeInOutSine,
  TwEase.defaultValue: Curves.easeInOutSine,
  TwAlign.top: TextAlignVertical.top,
  TwAlign.middle: TextAlignVertical.center,
  TwAlign.bottom: TextAlignVertical.bottom,
  TwTextAlign.left: TextAlign.left,
  TwTextAlign.center: TextAlign.center,
  TwTextAlign.right: TextAlign.right,
  TwTextAlign.start: TextAlign.left,
  TwTextAlign.end: TextAlign.right,
  TwTextTruncate.defaultValue: TextOverflow.ellipsis,
  TwTextTruncate.ellipsis: TextOverflow.ellipsis,
  TwTextTruncate.clip: TextOverflow.clip,
  TwTextWrapped.wrap: true,
  TwTextWrapped.nowrap: false,
  TwWhitespace.nowrap: false,
  TwWhitespace.normal: true,
  TwFillDirection.defaultValue: Axis.horizontal,
  TwFillDirection.row: Axis.horizontal,
  TwFillDirection.col: Axis.vertical,
  TwFlexMode.one: TwFlexFit.fill,
  TwFlexMode.auto: TwFlexFit.fill,
  TwFlexMode.initial: TwFlexFit.shrink,
  TwFlexMode.none: TwFlexFit.none,
  TwFlexMode.grow: TwFlexFit.grow,
  TwFlexMode.shrink: TwFlexFit.shrink,
  TwFlexWrap.wrap: true,
  TwFlexWrap.nowrap: false,
  TwItemAlignment.auto: CrossAxisAlignment.start,
  TwItemAlignment.start: CrossAxisAlignment.start,
  TwItemAlignment.center: CrossAxisAlignment.center,
  TwItemAlignment.end: CrossAxisAlignment.end,
  TwItemAlignment.stretch: CrossAxisAlignment.stretch,
  TwObject.cover: BoxFit.cover,
  TwObject.contain: BoxFit.contain,
  TwObject.fill: BoxFit.fill,
  TwOverflow.hidden: Clip.hardEdge,
  TwOverflow.clip: Clip.hardEdge,
  TwOverflow.visible: Clip.none,
  TwOrder.base: 1,
  TwOrder.first: -9999,
  TwOrder.last: 9999,
  TwZ.base: 1,
  TwVisibility.hidden: false,
  TwVisibility.visible: true,
  TwPointerEvents.none: false,
  TwPointerEvents.auto: true,
};
