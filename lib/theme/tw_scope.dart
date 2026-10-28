import 'package:flutter/widgets.dart';
import 'package:mix/mix.dart';

import 'tw_colors.dart';
import 'tw_tokens.dart';

export 'tw_colors.dart';
export 'tw_tokens.dart';

/// [MixScope] preloaded with every Tailwind token from tilly.
MixScope twScope({required Widget child, Key? key}) => MixScope(
  key: key,
  colors: twColors,
  spaces: twSpaces,
  doubles: twDoubles,
  radii: twRadii,
  breakpoints: twBreakpoints,
  boxShadows: twBoxShadows,
  shadows: twTextShadows,
  textStyles: twTextStyles,
  fontWeights: twFontWeights,
  tokens: twMiscTokens,
  child: child,
);
