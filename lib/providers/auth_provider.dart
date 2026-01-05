//lib/providers/auth_provider.dart
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:securitymantis/screens/login_screen.dart';
import 'package:securitymantis/screens/main_screen.dart';
import 'package:securitymantis/services/supabase_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Cargar las variables del archivo .env
  await dotenv.load(fileName: ".env");

  // Obtener las llaves desde el archivo .env
  final String kSupabaseUrl = dotenv.env['SUPABASE_URL'] ?? '';
  final String kSupabaseAnonKey = dotenv.env['SUPABASE_ANON_KEY'] ?? '';

  // Validar que las variables existen
  if (kSupabaseUrl.isEmpty || kSupabaseAnonKey.isEmpty) {
    print('❌ ERROR: Variables de Supabase no encontradas en .env');
    print('SUPABASE_URL: ${kSupabaseUrl.isEmpty ? 'NO ENCONTRADO' : 'OK'}');
    print('SUPABASE_ANON_KEY: ${kSupabaseAnonKey.isEmpty ? 'NO ENCONTRADO' : 'OK'}');
    runApp(const ErrorApp(message: 'Error de configuración: Verifica el archivo .env'));
    return;
  }

  try {
    print('🔄 Inicializando Supabase...');
    await SupabaseService.initialize(
      supabaseUrl: kSupabaseUrl,
      supabaseAnonKey: kSupabaseAnonKey,
    );
    print('✅ Supabase inicializado correctamente');
    
    runApp(const MantisApp());
  } catch (e) {
    print('❌ Error inicializando Supabase: $e');
    runApp(ErrorApp(message: 'Error inicializando la aplicación: $e'));
  }
}

class MantisApp extends StatelessWidget {
  const MantisApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Mantis Access',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF0A0E27),
        colorScheme: const ColorScheme.dark(primary: Colors.cyan),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF1A1D3A),
          elevation: 0,
        ),
      ),
      home: const AuthGate(),
    );
  }
}

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  final SupabaseService _svc = SupabaseService();
  bool _loading = true;
  bool _logged = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _checkSession();
  }

  Future<void> _checkSession() async {
    try {
      // Se asume que Supabase fue inicializado en main(); validateSession lanzará excepción si no es así.
      final op = await _svc.validateSession();
      setState(() {
        _logged = op != null;
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = 'Error verificando sesión: $e';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        backgroundColor: Color(0xFF0A0E27),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircularProgressIndicator(color: Colors.cyan),
              SizedBox(height: 20),
              Text(
                'Verificando sesión...',
                style: TextStyle(color: Colors.white),
              ),
            ],
          ),
        ),
      );
    }

    if (_error != null) {
      return Scaffold(
        backgroundColor: Color(0xFF0A0E27),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(20.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.error, color: Colors.red, size: 64),
                SizedBox(height: 20),
                Text(
                  'Error',
                  style: TextStyle(color: Colors.white, fontSize: 24),
                ),
                SizedBox(height: 10),
                Text(
                  _error!,
                  style: TextStyle(color: Colors.white70),
                  textAlign: TextAlign.center,
                ),
                SizedBox(height: 30),
                ElevatedButton(
                  onPressed: () => _checkSession(),
                  child: Text('Reintentar'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return _logged ? const MainScreen() : const LoginScreen();
  }
}

// Widget para mostrar errores de configuración
class ErrorApp extends StatelessWidget {
  final String message;
  
  const ErrorApp({super.key, required this.message});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        backgroundColor: Colors.red[900],
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(20.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.error_outline, color: Colors.white, size: 64),
                SizedBox(height: 20),
                Text(
                  'Error de Configuración',
                  style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold),
                ),
                SizedBox(height: 20),
                Text(
                  message,
                  style: TextStyle(color: Colors.white, fontSize: 16),
                  textAlign: TextAlign.center,
                ),
                SizedBox(height: 20),
                Text(
                  'Verifica que tu archivo .env contenga:',
                  style: TextStyle(color: Colors.white70),
                ),
                SizedBox(height: 10),
                Text(
                  'SUPABASE_URL=tu_url\nSUPABASE_ANON_KEY=tu_key',
                  style: TextStyle(color: Colors.white, fontFamily: 'monospace'),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}