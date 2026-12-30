// lib/utils/error_handler.dart
//
// Ancien nom, conservé pour ses appelants : tout passe par `YkSnack`.

import 'package:flutter/widgets.dart';
import 'package:yeki/core/design/components/components.dart';

class ErrorHandler {
  static void showError(BuildContext context, String message) => YkSnack.error(context, message);
  static void showSuccess(BuildContext context, String message) => YkSnack.success(context, message);
  static void showWarning(BuildContext context, String message) => YkSnack.warning(context, message);
}
