// lib/widgets/otp_input.dart
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

/// Owns the six single-character controllers and focus nodes for an OTP field.
class OtpInputController {
  OtpInputController({this.length = 6})
      : controllers = List.generate(length, (_) => TextEditingController()),
        focusNodes = List.generate(length, (_) => FocusNode());

  final int length;
  final List<TextEditingController> controllers;
  final List<FocusNode> focusNodes;

  String get text => controllers.map((controller) => controller.text).join();

  bool get isComplete => text.length == length && !text.contains(RegExp(r'\D'));

  void clear() {
    for (final controller in controllers) {
      controller.clear();
    }
    if (focusNodes.isNotEmpty) {
      focusNodes.first.requestFocus();
    }
  }

  void dispose() {
    for (final controller in controllers) {
      controller.dispose();
    }
    for (final node in focusNodes) {
      node.dispose();
    }
  }
}

/// A responsive 6-digit OTP field with automatic focus movement and paste
/// support. Matches the Lumos Store black/white authentication design.
class OtpInput extends StatelessWidget {
  const OtpInput({
    super.key,
    required this.controller,
    this.onChanged,
    this.enabled = true,
    this.hasError = false,
  });

  final OtpInputController controller;
  final ValueChanged<String>? onChanged;
  final bool enabled;
  final bool hasError;

  void _handleChanged(int index, String raw) {
    final digits = raw.replaceAll(RegExp(r'\D'), '');

    if (digits.isEmpty) {
      controller.controllers[index].clear();
      onChanged?.call(controller.text);
      return;
    }

    final characters = digits.split('');
    var cursor = index;
    for (final character in characters) {
      if (cursor >= controller.length) break;
      controller.controllers[cursor].text = character;
      cursor += 1;
    }

    if (cursor < controller.length) {
      controller.focusNodes[cursor].requestFocus();
    } else {
      controller.focusNodes[controller.length - 1].requestFocus();
    }
    onChanged?.call(controller.text);
  }

  KeyEventResult _handleKeyEvent(int index, KeyEvent event) {
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.backspace &&
        controller.controllers[index].text.isEmpty &&
        index > 0) {
      controller.controllers[index - 1].clear();
      controller.focusNodes[index - 1].requestFocus();
      onChanged?.call(controller.text);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final borderColor = hasError ? Colors.black : Colors.grey.shade300;

    return LayoutBuilder(
      builder: (context, constraints) {
        final gap = constraints.maxWidth < 320 ? 6.0 : 8.0;
        return Row(
          children: List.generate(controller.length, (index) {
            return Expanded(
              child: Padding(
                padding: EdgeInsets.only(
                  right: index == controller.length - 1 ? 0 : gap,
                ),
                child: Focus(
                  canRequestFocus: false,
                  onKeyEvent: (_, event) => _handleKeyEvent(index, event),
                  child: TextField(
                    controller: controller.controllers[index],
                    focusNode: controller.focusNodes[index],
                    enabled: enabled,
                    keyboardType: TextInputType.number,
                    textAlign: TextAlign.center,
                    textInputAction: index == controller.length - 1
                        ? TextInputAction.done
                        : TextInputAction.next,
                    cursorColor: Colors.black,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      color: Colors.black,
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                    ],
                    decoration: InputDecoration(
                      counterText: '',
                      filled: true,
                      fillColor: enabled ? Colors.white : Colors.grey.shade50,
                      contentPadding: const EdgeInsets.symmetric(vertical: 14),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: borderColor),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide:
                            const BorderSide(color: Colors.black, width: 1.4),
                      ),
                      disabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: Colors.grey.shade200),
                      ),
                    ),
                    onChanged: (value) {
                      _handleChanged(index, value);
                    },
                  ),
                ),
              ),
            );
          }),
        );
      },
    );
  }
}
