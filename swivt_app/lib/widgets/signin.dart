import 'package:flutter/material.dart';
import 'package:flutter_signin_button/flutter_signin_button.dart';

import '../theme/theme.dart';
import 'ui.dart';

/// A social sign-in button: the provider and its official mark come from
/// flutter_signin_button ([Buttons]), drawn as Swivt's own pill so it sits
/// with [SwButton] instead of the package's square 36px Material button.
class SwSignInButton extends StatelessWidget {
  const SwSignInButton(
    this.provider, {
    super.key,
    required this.onPressed,
    this.text,
  });

  final Buttons provider;
  final VoidCallback? onPressed;

  /// Overrides the default "Continue with …" label.
  final String? text;

  static const _pkg = 'flutter_signin_button';

  String get _name => switch (provider) {
    Buttons.Google || Buttons.GoogleDark => 'Google',
    Buttons.Apple || Buttons.AppleDark => 'Apple',
    Buttons.Facebook || Buttons.FacebookNew => 'Facebook',
    Buttons.Microsoft => 'Microsoft',
    Buttons.Email => 'email',
    _ => provider.name,
  };

  Widget get _mark => switch (provider) {
    // The package's light Google mark is the "G" on white, so it sits in a
    // small white disc on the dark pill.
    Buttons.Google || Buttons.GoogleDark => ClipOval(
      child: Image.asset(
        'assets/logos/google_light.png',
        package: _pkg,
        width: 24,
        height: 24,
        fit: BoxFit.cover,
      ),
    ),
    Buttons.Facebook || Buttons.FacebookNew => ClipOval(
      child: Image.asset(
        'assets/logos/facebook_new.png',
        package: _pkg,
        width: 22,
        height: 22,
      ),
    ),
    Buttons.Apple ||
    Buttons.AppleDark => Icon(Icons.apple, size: 22, color: Sw.text),
    _ => Icon(Icons.mail_outline_rounded, size: 20, color: Sw.text),
  };

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final label = text ?? 'Continue with $_name';
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      excludeSemantics: true,
      child: PressScale(
        enabled: enabled,
        child: AnimatedOpacity(
          duration: Sw.fast,
          opacity: enabled ? 1 : 0.5,
          child: SizedBox(
            height: 54,
            width: double.infinity,
            child: Material(
              color: Colors.transparent,
              shape: StadiumBorder(
                side: BorderSide(color: Sw.lineStrong, width: 1.2),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onPressed,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 22),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _mark,
                      const SizedBox(width: 12),
                      Flexible(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: T.label.copyWith(
                            color: Sw.text,
                            fontSize: 15.5,
                            letterSpacing: -0.1,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
