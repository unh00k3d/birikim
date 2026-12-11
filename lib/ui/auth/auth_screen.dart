import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/birikim_theme.dart';
import '../shared/birikim_button.dart';
import '../shared/birikim_input.dart';
import '../shared/birikim_segmented.dart';
import 'auth_view_model.dart';

/// S1 — Sign in / Sign up (design handoff "S1", screens 01, 02, 20). Shown by
/// [AuthGate] while nobody is signed in; success swaps it for the dashboard.
class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  // Owned here, not by the fields, so typed values survive switching
  // between "Giriş yap" and "Hesap oluştur" (the name field comes and goes).
  late final AuthViewModel _vm = context.read<AuthViewModel>();
  late final _name = TextEditingController(text: _vm.name);
  late final _email = TextEditingController(text: _vm.email);
  late final _password = TextEditingController(text: _vm.password);
  late final _repeat = TextEditingController(text: _vm.passwordRepeat);

  @override
  void dispose() {
    for (final c in [_name, _email, _password, _repeat]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<AuthViewModel>();
    final signUp = vm.mode == AuthMode.signUp;
    final cta = signUp ? 'Hesap oluştur' : 'Giriş yap';
    final submit = vm.busy ? null : vm.submit;

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(_padX, _padTop, _padX, _padBottom),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: _blockGap,
            children: [
              const _BrandBlock(),
              BirikimSegmented<AuthMode>(
                segments: const [
                  BirikimSegment(AuthMode.signIn, 'Giriş yap'),
                  BirikimSegment(AuthMode.signUp, 'Hesap oluştur'),
                ],
                selected: signUp ? AuthMode.signUp : AuthMode.signIn,
                onChanged: vm.setMode,
                height: _segmentHeight,
                fontSize: 14,
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: BirikimSpace.fieldGap,
                children: [
                  if (signUp)
                    BirikimTextField(
                      key: const ValueKey('name'),
                      label: 'Ad soyad',
                      hint: 'Elif Yıldız',
                      controller: _name,
                      onChanged: (v) => vm.name = v,
                      keyboardType: TextInputType.name,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.name],
                    ),
                  BirikimTextField(
                    key: const ValueKey('email'),
                    label: 'E-posta',
                    hint: 'ornek@eposta.com',
                    controller: _email,
                    onChanged: (v) => vm.email = v,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.email],
                  ),
                  BirikimTextField(
                    key: const ValueKey('password'),
                    label: 'Şifre',
                    hint: 'En az 6 karakter',
                    controller: _password,
                    onChanged: (v) => vm.password = v,
                    obscureText: true,
                    textInputAction: signUp ? TextInputAction.next : TextInputAction.done,
                    onSubmitted: signUp ? null : (_) => submit?.call(),
                    autofillHints: [signUp ? AutofillHints.newPassword : AutofillHints.password],
                  ),
                  if (signUp)
                    BirikimTextField(
                      key: const ValueKey('repeat'),
                      label: 'Şifre tekrar',
                      controller: _repeat,
                      onChanged: (v) => vm.passwordRepeat = v,
                      obscureText: true,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => submit?.call(),
                      autofillHints: const [AutofillHints.newPassword],
                    ),
                  if (vm.error != null) AuthMessageBox(vm.error!),
                  Padding(
                    padding: const EdgeInsets.only(top: _ctaGap),
                    child: BirikimButton(label: cta, onPressed: submit),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Gold "B" mark, the "Birikim" wordmark and the one-line pitch.
class _BrandBlock extends StatelessWidget {
  const _BrandBlock();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(top: _brandTop),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: _brandGap,
        children: [
          ExcludeSemantics(
            child: Container(
              width: _markSize,
              height: _markSize,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: c.gold, shape: BoxShape.circle),
              child: Text('B', style: display(24, c.surface, height: 1)),
            ),
          ),
          Semantics(
            header: true,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text('Birikim', style: display(44, c.ink, height: 1, ls: -0.02)),
            ),
          ),
          Text(
            'Altın, döviz, kripto ve mevduatınız tek bir toplamda. '
            'Ve asıl soru: birikiminiz enflasyonu yendi mi?',
            style: ui(16, FontWeight.w400, c.inkMuted, height: 1.45),
          ),
        ],
      ),
    );
  }
}

/// S1 message box (radius 12, padding 12/14, 14/500): the first error on
/// `negativeBg`.
class AuthMessageBox extends StatelessWidget {
  const AuthMessageBox(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: BirikimSpace.inputPadX),
        decoration: BoxDecoration(
          color: c.negativeBg,
          borderRadius: BorderRadius.circular(BirikimRadius.input),
        ),
        child: Text(message, style: ui(14, FontWeight.w500, c.negativeInk, height: 1.4)),
      ),
    );
  }
}

// S1 layout from the prototype (`padding: 40px 28px 32px; gap: 28px`).
const _padX = 28.0, _padTop = 40.0, _padBottom = 32.0, _blockGap = 28.0;
const _brandTop = 24.0, _brandGap = 14.0, _markSize = 44.0;

/// Auth segmented control height (tokens: 40 for auth).
const _segmentHeight = 40.0;

/// Extra space above the main button (prototype `margin-top: 4px`).
const _ctaGap = 4.0;
