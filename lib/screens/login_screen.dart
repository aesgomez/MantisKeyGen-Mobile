import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:securitymantis/services/supabase_service.dart';
import 'main_screen.dart';

class LoginScreen extends StatefulWidget {
  final bool sessionExpired;

  const LoginScreen({
    Key? key,
    this.sessionExpired = false,
  }) : super(key: key);

  @override
  _LoginScreenState createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _userCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _totpCtrl = TextEditingController();

  bool _loading = false;
  bool _showPassword = false;
  bool _usePassword = true;
  bool _useTOTP = false;
  Operator? _currentOperator;
  bool _hasTOTP = false;

  final _supabaseService = SupabaseService();

  @override
  void initState() {
    super.initState();

    if (widget.sessionExpired) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Sesion cerrada por seguridad'),
          backgroundColor: Colors.orange,
          duration: Duration(seconds: 3),
        ));
      });
    }
    //_userCtrl.addListener(_onUsernameChanged);
  }

  @override
  void dispose() {
    _userCtrl.removeListener(_onUsernameChanged);
    _userCtrl.dispose();
    _passCtrl.dispose();
    _totpCtrl.dispose();
    super.dispose();
  }

  void _onUsernameChanged() async {
    if (_userCtrl.text.trim().length > 3) {
      await _checkAuthMethods();
    }
  }

  Future<void> _checkAuthMethods() async {
    try {
      final methods =
          await _supabaseService.getAuthMethods(_userCtrl.text.trim());
      setState(() {
        _hasTOTP = methods['has_totp'] == true;
        _currentOperator = methods['operator'];
      });
    } catch (e) {
      // Ignorar errores, el usuario puede no existir
    }
  }

  Future<void> _login() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _loading = true);

    try {
      final res = await _supabaseService.operatorLogin(
        username: _userCtrl.text.trim(),
        password: _passCtrl.text,
      );

      if (!mounted) return;

      if (res.success) {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const MainScreen()),
          (route) => false,
        );
      } else {
        _showSnack(res.error ?? 'Login fallido');
      }
    } catch (e) {
      if (mounted) _showSnack('Error: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _showSnack(String msg, {bool isWarning = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isWarning ? Colors.orange : Colors.red,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _clearFields() {
    HapticFeedback.selectionClick();
    _userCtrl.clear();
    _passCtrl.clear();
    _totpCtrl.clear();
    setState(() {
      _usePassword = true;
      /* _useTOTP = false; */
      _hasTOTP = false;
      _currentOperator = null;
    });
  }

  void _toggleAuthMethod(String method) {
    setState(() {
      if (method == 'password') {
        _usePassword = true;
        /*  _useTOTP = false; */
      } else {
        _usePassword = false;
        /* _useTOTP = true; */
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final bgGradient = const LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        Color(0xFF0A0E27),
        Color(0xFF1A1D3A),
        Color(0xFF2D3748),
      ],
    );

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(gradient: bgGradient),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Card(
                  color: const Color(0xFF1A1D3A),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  elevation: 10,
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Form(
                      key: _form,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const SizedBox(height: 4),
                          const Icon(Icons.security,
                              color: Colors.cyan, size: 48),
                          const SizedBox(height: 8),
                          const Text(
                            'Mantis Access',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _hasTOTP
                                ? 'Múltiples métodos disponibles'
                                : 'Autenticación con contraseña',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(height: 24),

                          // Campo de Usuario
                          TextFormField(
                            controller: _userCtrl,
                            style: const TextStyle(color: Colors.white),
                            decoration: InputDecoration(
                              labelText: 'Usuario',
                              labelStyle:
                                  const TextStyle(color: Colors.white70),
                              prefixIcon:
                                  const Icon(Icons.person, color: Colors.cyan),
                              filled: true,
                              fillColor: const Color(0xFF0A0E27),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(
                                    color: Colors.cyan, width: 2),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(
                                    color: Colors.cyan, width: 2),
                              ),
                            ),
                            textInputAction: TextInputAction.next,
                            validator: (v) => (v == null || v.trim().isEmpty)
                                ? 'Ingrese su usuario'
                                : null,
                          ),
                          const SizedBox(height: 16),

                          // Selector de Método de Autenticación
                          /* if (_hasTOTP && _userCtrl.text.isNotEmpty) ...[
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: const Color(0xFF0A0E27),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: Colors.cyan),
                              ),
                              /* child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Método de autenticación:',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: _AuthMethodButton(
                                          icon: Icons.lock,
                                          title: 'Contraseña',
                                          subtitle: 'Usar mi contraseña',
                                          isSelected: _usePassword,
                                          onTap: () =>
                                              _toggleAuthMethod('password'),
                                        ),
                                      ),
                                      /* const SizedBox(width: 8),
                                      Expanded(
                                        child: _AuthMethodButton(
                                          icon: Icons.security,
                                          title: 'TOTP',
                                          subtitle: 'Código de verificación',
                                          isSelected: _useTOTP,
                                          onTap: () => _toggleAuthMethod('totp'),
                                        ), 
                                      ),*/
                                    ],
                                  ),
                                ],
                              ), */
                            ),
                            const SizedBox(height: 16),
                          ], */

                          // Campo de Contraseña (condicional)
                          if (_usePassword) ...[
                            TextFormField(
                              controller: _passCtrl,
                              obscureText: !_showPassword,
                              style: const TextStyle(color: Colors.white),
                              decoration: InputDecoration(
                                labelText: 'Contraseña',
                                labelStyle:
                                    const TextStyle(color: Colors.white70),
                                prefixIcon:
                                    const Icon(Icons.lock, color: Colors.cyan),
                                suffixIcon: IconButton(
                                  onPressed: () => setState(
                                      () => _showPassword = !_showPassword),
                                  icon: Icon(
                                    _showPassword
                                        ? Icons.visibility_off
                                        : Icons.visibility,
                                    color: Colors.white70,
                                  ),
                                ),
                                filled: true,
                                fillColor: const Color(0xFF0A0E27),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide:
                                      const BorderSide(color: Colors.cyan),
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: const BorderSide(
                                      color: Colors.cyan, width: 2),
                                ),
                              ),
                              textInputAction: TextInputAction.done,
                              onFieldSubmitted: (_) => _login(),
                              validator: _usePassword
                                  ? (v) => (v == null || v.isEmpty)
                                      ? 'Ingrese su contraseña'
                                      : null
                                  : null,
                            ),
                            const SizedBox(height: 8),
                            if (!_hasTOTP)
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 8),
                                child: Text(
                                  _currentOperator?.name != null
                                      ? 'Bienvenido ${_currentOperator!.name}'
                                      : 'Autenticación con contraseña',
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                          ],

                          // Campo TOTP (condicional)
                          /* if (_useTOTP) ...[
                            TextFormField(
                              controller: _totpCtrl,
                              style: const TextStyle(color: Colors.white),
                              decoration: InputDecoration(
                                labelText: 'Código de verificación',
                                hintText: '000000',
                                hintStyle: const TextStyle(color: Colors.white38),
                                labelStyle: const TextStyle(color: Colors.white70),
                                prefixIcon: const Icon(Icons.security, color: Colors.orange),
                                filled: true,
                                fillColor: const Color(0xFF0A0E27),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: const BorderSide(color: Colors.orange, width: 2),
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: const BorderSide(color: Colors.orange, width: 2),
                                ),
                              ),
                              keyboardType: TextInputType.number,
                              maxLength: 6,
                              textInputAction: TextInputAction.done,
                              onFieldSubmitted: (_) => _login(),
                              validator: _useTOTP ? (v) => (v == null || v.trim().isEmpty)
                                  ? 'Ingrese el código TOTP'
                                  : v.trim().length != 6
                                      ? 'El código debe tener 6 dígitos'
                                      : null : null,
                            ),
                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Colors.orange.withOpacity(0.1),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: Colors.orange.withOpacity(0.3)),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.info_outline, color: Colors.orange, size: 20),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        const Text(
                                          'Autenticación TOTP',
                                          style: TextStyle(
                                            color: Colors.orange,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 12,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          'Abre Google Authenticator e ingresa el código de 6 dígitos',
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: Colors.orange.shade200,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ], */

                          const SizedBox(height: 24),

                          // Botón de Login
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton.icon(
                              onPressed: _loading ? null : _login,
                              style: ElevatedButton.styleFrom(
                                backgroundColor:
                                    _useTOTP ? Colors.orange : Colors.cyan,
                                foregroundColor: Colors.white,
                                padding:
                                    const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              icon: _loading
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : Icon(
                                      _useTOTP ? Icons.security : Icons.login),
                              label: Text(_loading
                                  ? 'Ingresando...'
                                  : _useTOTP
                                      ? 'Verificar Código'
                                      : 'Ingresar'),
                            ),
                          ),
                          const SizedBox(height: 8),

                          // Botón de Limpiar
                          TextButton(
                            onPressed: _loading ? null : _clearFields,
                            child: const Text(
                              'Limpiar',
                              style: TextStyle(color: Colors.white70),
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
        ),
      ),
    );
  }
}

// Widget auxiliar para botones de método de autenticación
class _AuthMethodButton extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool isSelected;
  final VoidCallback onTap;

  const _AuthMethodButton({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isSelected ? Colors.cyan.withOpacity(0.2) : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected ? Colors.cyan : Colors.grey.withOpacity(0.3),
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Column(
          children: [
            Icon(icon,
                color: isSelected ? Colors.cyan : Colors.white70, size: 20),
            const SizedBox(height: 4),
            Text(
              title,
              style: TextStyle(
                color: isSelected ? Colors.cyan : Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 12,
              ),
            ),
            Text(
              subtitle,
              style: TextStyle(
                color: isSelected ? Colors.cyan.shade200 : Colors.white70,
                fontSize: 10,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
