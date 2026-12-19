import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/theme.dart';
import 'ui.dart';

String _digits(String text) => text.replaceAll(RegExp(r'\D'), '');

bool _prefixOk(String digits) => RegExp(r'^(99|98|88|89)').hasMatch(digits);

/// Whether [text] is a whole Malawi mobile number, without its +265.
bool phoneOk(String text) =>
    _digits(text).length == 9 && _prefixOk(_digits(text));

/// [text] as the API takes it.
String fullPhone(String text) => '+265${_digits(text)}';

/// The API's own rule for a new password.
bool newPasswordOk(String text) =>
    text.length >= 8 &&
    RegExp(r'\p{L}', unicode: true).hasMatch(text) &&
    RegExp(r'\p{N}', unicode: true).hasMatch(text);

/// A Malawi mobile number, typed after a fixed +265.
class PhoneField extends StatelessWidget {
  const PhoneField({
    super.key,
    required this.controller,
    required this.onChanged,
    this.autofocus = false,
  });
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final digits = _digits(controller.text);
    return SwField(
      controller: controller,
      hint: '99 123 4567',
      autofocus: autofocus,
      prefix: Padding(
        padding: const EdgeInsets.only(left: 18, right: 6),
        child: Center(
          widthFactor: 1,
          child: Text('+265', style: T.label.regular.fig.tint(Sw.text2)),
        ),
      ),
      keyboardType: TextInputType.phone,
      errorText: digits.length >= 2 && !_prefixOk(digits)
          ? 'Use an Airtel (99, 98) or TNM (88, 89) number'
          : null,
      inputFormatters: [
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(9),
      ],
      textInputAction: TextInputAction.next,
      onChanged: onChanged,
    );
  }
}

/// A password, hidden until its eye is tapped. A [fresh] one is checked
/// against the API's rule as it is typed.
class PasswordField extends StatefulWidget {
  const PasswordField({
    super.key,
    required this.controller,
    required this.onChanged,
    this.hint = 'Password',
    this.fresh = false,
    this.autofocus = false,
    this.onSubmitted,
  });
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final String hint;
  final bool fresh;
  final bool autofocus;

  /// Makes this the form's last field.
  final VoidCallback? onSubmitted;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _shown = false;

  @override
  Widget build(BuildContext context) {
    final text = widget.controller.text;
    return SwField(
      controller: widget.controller,
      hint: widget.hint,
      autofocus: widget.autofocus,
      obscureText: !_shown,
      keyboardType: TextInputType.visiblePassword,
      textInputAction: widget.onSubmitted == null
          ? TextInputAction.next
          : TextInputAction.done,
      errorText: widget.fresh && text.isNotEmpty && !newPasswordOk(text)
          ? 'Use at least 8 characters, with a letter and a number'
          : null,
      suffix: IconButton(
        tooltip: _shown ? 'Hide password' : 'Show password',
        onPressed: () => setState(() => _shown = !_shown),
        icon: Icon(
          _shown ? Icons.visibility_off_outlined : Icons.visibility_outlined,
          size: 20,
          color: Sw.text2,
        ),
      ),
      onChanged: widget.onChanged,
      onSubmitted: (_) => widget.onSubmitted?.call(),
    );
  }
}

/// The 6-digit code the API sends.
class CodeField extends StatelessWidget {
  const CodeField({
    super.key,
    required this.controller,
    required this.onChanged,
    this.onSubmitted,
  });
  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  /// Makes this the form's last field.
  final VoidCallback? onSubmitted;

  @override
  Widget build(BuildContext context) => SwField(
    controller: controller,
    hint: '6-digit code',
    autofocus: true,
    keyboardType: TextInputType.number,
    inputFormatters: [
      FilteringTextInputFormatter.digitsOnly,
      LengthLimitingTextInputFormatter(6),
    ],
    textInputAction: onSubmitted == null
        ? TextInputAction.next
        : TextInputAction.done,
    onChanged: onChanged,
    onSubmitted: (_) => onSubmitted?.call(),
  );
}
