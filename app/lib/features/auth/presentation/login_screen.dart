import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/brand_header.dart';
import '../domain/validators.dart';
import 'auth_controller.dart';
import 'auth_form_widgets.dart';

String authErrorMessage(Object error) {
  if (error is ServerException && error.code == 'INVALID_CREDENTIALS') {
    return 'E-mail ou senha incorretos.';
  }
  if (error is ServerException && error.code == 'EMAIL_TAKEN') {
    return 'Este e-mail já está cadastrado.';
  }
  if (error is ServerException && error.status == 429) {
    return 'Muitas tentativas. Aguarde um minuto e tente de novo.';
  }
  return messageFor(error);
}

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _submitting = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _submitting = true);
    try {
      await ref
          .read(authControllerProvider.notifier)
          .login(_email.text, _password.text);
      if (mounted) context.go(Routes.home);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(authErrorMessage(e))));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(Gaps.l),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: AutofillGroup(
                child: Form(
                  key: _formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const BrandHeader(),
                      const SizedBox(height: Gaps.l),
                      TextFormField(
                        controller: _email,
                        enabled: !_submitting,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        autofillHints: const [AutofillHints.email],
                        validator: validateEmail,
                        decoration: const InputDecoration(
                          labelText: 'E-mail',
                          prefixIcon: Icon(Icons.mail_outline_rounded),
                        ),
                      ),
                      const SizedBox(height: Gaps.m),
                      PasswordField(
                        controller: _password,
                        enabled: !_submitting,
                        validator: (v) =>
                            (v == null || v.isEmpty) ? 'Informe sua senha.' : null,
                        onSubmitted: _submit,
                      ),
                      const SizedBox(height: Gaps.l),
                      SubmitButton(
                        label: 'Entrar',
                        loading: _submitting,
                        onPressed: _submit,
                      ),
                      const SizedBox(height: Gaps.s),
                      TextButton(
                        onPressed:
                            _submitting ? null : () => context.go(Routes.register),
                        child: const Text('Criar uma conta'),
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
