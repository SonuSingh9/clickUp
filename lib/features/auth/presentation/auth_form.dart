import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/illustrations.dart';
import '../../../core/widgets/motion.dart';
import '../bloc/auth_bloc.dart';

/// Shared layout for login & signup: split hero on desktop, gradient header + sheet on phones.
class AuthScaffold extends StatelessWidget {
  const AuthScaffold({super.key, required this.title, required this.subtitle, required this.children});

  final String title;
  final String subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return BlocListener<AuthBloc, AuthState>(
      listener: (context, state) {
        if (state is Unauthenticated && state.error != null) {
          showSnack(context, state.error!, icon: Icons.error_outline_rounded);
        }
      },
      child: Scaffold(
        body: LayoutBuilder(builder: (context, c) {
          final form = _FormColumn(title: title, subtitle: subtitle, children: children);
          if (c.maxWidth >= kWideLayoutBreakpoint) {
            return Row(children: [
              const Expanded(flex: 11, child: _HeroPanel()),
              Expanded(
                flex: 9,
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 48, vertical: 32),
                    child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 400), child: form),
                  ),
                ),
              ),
            ]);
          }
          final tall = c.maxHeight >= 760;
          return SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: c.maxHeight),
              child: Column(children: [
                _MobileHeader(showArt: tall),
                Transform.translate(
                  offset: const Offset(0, -28),
                  child: Container(
                    width: double.infinity,
                    constraints: const BoxConstraints(maxWidth: 520),
                    padding: const EdgeInsets.fromLTRB(24, 28, 24, 12),
                    decoration: BoxDecoration(
                      color: context.canvas,
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
                    ),
                    child: form,
                  ),
                ),
              ]),
            ),
          );
        }),
      ),
    );
  }
}

class _FormColumn extends StatelessWidget {
  const _FormColumn({required this.title, required this.subtitle, required this.children});
  final String title;
  final String subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      FadeSlideIn(child: Text(title, style: context.text.headlineMedium)),
      const SizedBox(height: 8),
      FadeSlideIn(index: 1, child: Text(subtitle, style: context.text.bodyLarge?.copyWith(color: context.muted))),
      const SizedBox(height: 28),
      for (var i = 0; i < children.length; i++) FadeSlideIn(index: i + 2, child: children[i]),
    ]);
  }
}

class _HeroPanel extends StatelessWidget {
  const _HeroPanel();

  @override
  Widget build(BuildContext context) {
    const features = [
      (Icons.view_kanban_rounded, 'Lists & boards', 'Drag work across stages in a click.'),
      (Icons.bolt_rounded, 'Real-time', 'See teammates’ changes the moment they happen.'),
      (Icons.groups_rounded, 'Built for teams', 'Roles, assignees, comments and activity.'),
    ];
    return Padding(
      padding: const EdgeInsets.all(16),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: AuroraBackground(
          child: LayoutBuilder(builder: (context, c) {
            final artWidth = (c.maxWidth - 96).clamp(280.0, 520.0);
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(48, 40, 48, 40),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: c.maxHeight - 80),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  const AppWordmark(light: true),
                  const SizedBox(height: 32),
                  Center(child: FadeSlideIn(offset: const Offset(0, 30), child: HeroBoardIllustration(width: artWidth))),
                  const SizedBox(height: 36),
                  FadeSlideIn(
                    index: 2,
                    child: Text(
                      'Plan it. Track it.\nShip it together.',
                      style: context.text.displaySmall?.copyWith(color: Colors.white, fontSize: 38, height: 1.12),
                    ),
                  ),
                  const SizedBox(height: 24),
                  Wrap(spacing: 28, runSpacing: 16, children: [
                    for (var i = 0; i < features.length; i++)
                      FadeSlideIn(
                        index: 3 + i,
                        child: SizedBox(
                          width: 200,
                          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(10)),
                              child: Icon(features[i].$1, color: Colors.white, size: 18),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(features[i].$2, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                                const SizedBox(height: 2),
                                Text(features[i].$3, style: TextStyle(color: Colors.white.withValues(alpha: 0.78), fontSize: 12.5, height: 1.35)),
                              ]),
                            ),
                          ]),
                        ),
                      ),
                  ]),
                ]),
              ),
            );
          }),
        ),
      ),
    );
  }
}

class _MobileHeader extends StatelessWidget {
  const _MobileHeader({required this.showArt});
  final bool showArt;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: AuroraBackground(
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(24, 20, 24, showArt ? 44 : 52),
            child: Column(children: [
              const AppWordmark(light: true, size: 30),
              if (showArt) ...[
                const SizedBox(height: 18),
                FadeSlideIn(
                  offset: const Offset(0, 24),
                  child: SizedBox(height: 190, child: FittedBox(child: HeroBoardIllustration(width: 380))),
                ),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}

class SubmitButton extends StatelessWidget {
  const SubmitButton({super.key, required this.label, required this.onPressed});
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final loading = context.select((AuthBloc b) => b.state is AuthLoading);
    return GradientButton(label: label, loading: loading, onPressed: onPressed, height: 52);
  }
}

/// "or" divider + link to the other auth page.
class AuthSwitchLink extends StatelessWidget {
  const AuthSwitchLink({super.key, required this.prompt, required this.action, required this.onTap});
  final String prompt;
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Text(prompt, style: TextStyle(color: context.muted)),
        TextButton(onPressed: onTap, child: Text(action)),
      ]),
    );
  }
}

/// Animated 4-step bar under the signup password field.
class PasswordStrength extends StatelessWidget {
  const PasswordStrength({super.key, required this.password});
  final String password;

  int get score {
    if (password.isEmpty) return 0;
    var s = 0;
    if (password.length >= 8) s++;
    if (password.length >= 12) s++;
    if (RegExp(r'[A-Z]').hasMatch(password) && RegExp(r'[a-z]').hasMatch(password)) s++;
    if (RegExp(r'\d').hasMatch(password) && RegExp(r'[^A-Za-z0-9]').hasMatch(password)) s++;
    return s.clamp(1, 4);
  }

  @override
  Widget build(BuildContext context) {
    final s = score;
    const colors = [Color(0xFFE5484D), Color(0xFFF59E0B), Color(0xFF0EA5E9), Color(0xFF22C55E)];
    const labels = ['Weak', 'Okay', 'Good', 'Strong'];
    final color = s == 0 ? context.hairline : colors[s - 1];
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(children: [
        for (var i = 0; i < 4; i++) ...[
          Expanded(
            child: AnimatedContainer(
              duration: AppMotion.medium,
              curve: AppMotion.emphasized,
              height: 5,
              decoration: BoxDecoration(color: i < s ? color : context.hairline, borderRadius: BorderRadius.circular(3)),
            ),
          ),
          if (i < 3) const SizedBox(width: 6),
        ],
        const SizedBox(width: 12),
        AnimatedSwitcher(
          duration: AppMotion.fast,
          child: Text(
            s == 0 ? 'At least 8 characters' : labels[s - 1],
            key: ValueKey(s),
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: s == 0 ? context.muted : color),
          ),
        ),
      ]),
    );
  }
}

String? validateEmail(String? v) =>
    (v == null || !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v.trim())) ? 'Enter a valid email' : null;
