import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/app_config.dart';
import '../../core/theme/birikim_theme.dart';
import '../shared/birikim_button.dart';
import '../shared/birikim_input.dart';
import '../shared/birikim_segmented.dart';
import 'auth_view_model.dart';

/// S1 — Sign in / Sign up (design handoff "S1", screens 01, 02, 20). Shown by
/// [AuthGate] while nobody is signed in; success swaps it for the dashboard.
///
/// "Şifremi unuttum" switches to the reset form: only the email, and the
/// main button sends a reset link (US-1.4). "Google ile devam et" (US-1.3)
/// is only there when [google] is on, see [AppConfig.googleSignIn].
class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key, this.google = AppConfig.googleSignIn});

  final bool google;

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
    final forgot = vm.mode == AuthMode.forgot;
    final cta = switch (vm.mode) {
      AuthMode.signIn => 'Giriş yap',
      AuthMode.signUp => 'Hesap oluştur',
      AuthMode.forgot => 'Sıfırlama e-postası gönder',
    };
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
                    textInputAction: forgot ? TextInputAction.done : TextInputAction.next,
                    onSubmitted: forgot ? (_) => submit?.call() : null,
                    autofillHints: const [AutofillHints.email],
                  ),
                  if (!forgot)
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
                  if (vm.error != null) AuthMessageBox(vm.error!, shakes: vm.errorCount),
                  if (vm.info != null) AuthInfoBox(vm.info!),
                  Padding(
                    padding: const EdgeInsets.only(top: _ctaGap),
                    child: BirikimButton(label: cta, onPressed: submit),
                  ),
                  if (widget.google && !forgot)
                    BirikimButton.secondary(
                      label: 'Google ile devam et',
                      leading: const _GoogleMark(),
                      onPressed: vm.busy ? null : vm.signInWithGoogle,
                    ),
                  Center(
                    child: BirikimButton.text(
                      label: forgot ? 'Girişe dön' : 'Şifremi unuttum',
                      onPressed: () => vm.setMode(forgot ? AuthMode.signIn : AuthMode.forgot),
                    ),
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

/// The prototype's Google mark: a "G" in a 22 dp ink ring.
class _GoogleMark extends StatelessWidget {
  const _GoogleMark();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ExcludeSemantics(
      child: Container(
        width: _googleMark,
        height: _googleMark,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: c.ink, width: 1.5),
        ),
        child: Text('G', style: ui(12, FontWeight.w700, c.ink, height: 1)),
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

/// S1 error box (radius 12, padding 12/14, 14/500 on `negativeBg`): the
/// first validation error or why sign-in failed (US-1.5). Each failed
/// submit (a new [shakes] count) shakes it ±4 dp with a heavy haptic, reads
/// it out and scrolls it into view (handoff "Motion & haptics"). No shake
/// when animations are turned off.
class AuthMessageBox extends StatefulWidget {
  const AuthMessageBox(this.message, {super.key, this.shakes = 0});

  final String message;
  final int shakes;

  @override
  State<AuthMessageBox> createState() => _AuthMessageBoxState();
}

class _AuthMessageBoxState extends State<AuthMessageBox> with SingleTickerProviderStateMixin {
  late final _shake = AnimationController(vsync: this, duration: BirikimMotion.shake);

  /// The prototype's `bkshake` keyframes: 0, −4, +4, −2, 0 dp.
  static final _offset = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 0, end: -4), weight: 25),
    TweenSequenceItem(tween: Tween(begin: -4, end: 4), weight: 25),
    TweenSequenceItem(tween: Tween(begin: 4, end: -2), weight: 25),
    TweenSequenceItem(tween: Tween(begin: -2, end: 0), weight: 25),
  ]).chain(CurveTween(curve: Curves.easeOut));

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _signal());
  }

  @override
  void didUpdateWidget(AuthMessageBox old) {
    super.didUpdateWidget(old);
    if (old.shakes != widget.shakes || old.message != widget.message) _signal();
  }

  void _signal() {
    if (!mounted) return;
    HapticFeedback.heavyImpact();
    // Said on every failed submit, also when the message repeats (a live
    // region only speaks when its text changes).
    SemanticsService.sendAnnouncement(
      View.of(context),
      widget.message,
      Directionality.of(context),
      assertiveness: Assertiveness.assertive,
    );
    Scrollable.ensureVisible(
      context,
      duration: BirikimMotion.shake,
      alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
    );
    if (!MediaQuery.of(context).disableAnimations) _shake.forward(from: 0);
  }

  @override
  void dispose() {
    _shake.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AnimatedBuilder(
      animation: _shake,
      builder: (_, child) => Transform.translate(
        offset: Offset(_shake.isAnimating ? _offset.evaluate(_shake) : 0, 0),
        child: child,
      ),
      child: Semantics(
        container: true,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: BirikimSpace.inputPadX),
          decoration: BoxDecoration(
            color: c.negativeBg,
            borderRadius: BorderRadius.circular(BirikimRadius.input),
          ),
          child: Text(widget.message, style: ui(14, FontWeight.w500, c.negativeInk, height: 1.4)),
        ),
      ),
    );
  }
}

/// S1 success box (same shape as [AuthMessageBox], on `positiveBg`), e.g.
/// "Çıkış yapıldı." after signing out in S6. Read out when it appears.
class AuthInfoBox extends StatelessWidget {
  const AuthInfoBox(this.message, {super.key});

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
          color: c.positiveBg,
          borderRadius: BorderRadius.circular(BirikimRadius.input),
        ),
        child: Text(message, style: ui(14, FontWeight.w500, c.positiveInk, height: 1.4)),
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

const _googleMark = 22.0;
