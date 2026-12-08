import 'package:flutter_riverpod/flutter_riverpod.dart';

class A11yState {
  final double textScale; // 0.8 à 2.0
  final bool highContrast;
  const A11yState({this.textScale = 1.2, this.highContrast = false});
  A11yState copyWith({double? textScale, bool? highContrast}) => A11yState(
      textScale: textScale ?? this.textScale,
      highContrast: highContrast ?? this.highContrast);
}

class A11yNotifier extends Notifier<A11yState> {
  @override
  A11yState build() => const A11yState();
  void setScale(double v) => state = state.copyWith(textScale: v.clamp(0.8, 2.0));
  void setContrast(bool v) => state = state.copyWith(highContrast: v);
  // TODO étape suivante : synchroniser avec profiles.text_scale / high_contrast
}

final accessibilityProvider =
    NotifierProvider<A11yNotifier, A11yState>(A11yNotifier.new);
