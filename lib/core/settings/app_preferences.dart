import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Text size choices shown in Settings → Display.
enum TextSizeOption {
  normal('Normal', 1.0),
  large('Large', 1.15),
  extraLarge('Extra large', 1.3);

  const TextSizeOption(this.label, this.scale);

  final String label;
  final double scale;
}

/// App-wide preferences stored on the phone.
class AppPreferences {
  AppPreferences._();

  static final AppPreferences instance = AppPreferences._();

  static const String _prefTextSize = 'pref_text_size';

  /// Listened to by MaterialApp so the whole app rescales when it changes.
  final ValueNotifier<TextSizeOption> textSize = ValueNotifier(TextSizeOption.normal);

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_prefTextSize);
    textSize.value = TextSizeOption.values.firstWhere(
      (o) => o.name == saved,
      orElse: () => TextSizeOption.normal,
    );
  }

  Future<void> setTextSize(TextSizeOption option) async {
    textSize.value = option;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefTextSize, option.name);
  }
}
