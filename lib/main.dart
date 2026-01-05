//lib/main.dart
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
        // Tema unificado combinando ambos archivos
        scaffoldBackgroundColor: const Color(0xFF0A0E27),
        colorScheme: const ColorScheme.dark(
          primary: Colors.cyan,
          secondary: Colors.blue,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF1A1D3A),
          elevation: 0,
          centerTitle: true,
        ),
        cardTheme: CardTheme(
          color: const Color(0xFF1A1D3A),
          elevation: 4,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFF0A0E27),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: Colors.cyan),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: Colors.cyan),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: Colors.cyan, width: 2),
          ),
          labelStyle: const TextStyle(color: Colors.white70),
        ),
        textTheme: const TextTheme(
          titleLarge: TextStyle(
            color: Colors.white,
            fontSize: 22,
            fontWeight: FontWeight.bold,
          ),
          bodyLarge: TextStyle(color: Colors.white),
          bodyMedium: TextStyle(color: Colors.white70),
        ),
        useMaterial3: true,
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
      // Se asume que Supabase se inicializa en main(); validateSession manejará errores si no lo está.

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
        backgroundColor: const Color(0xFF0A0E27),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(20.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.error, color: Colors.red, size: 64),
                const SizedBox(height: 20),
                const Text(
                  'Error',
                  style: TextStyle(color: Colors.white, fontSize: 24),
                ),
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: const TextStyle(color: Colors.white70),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 30),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.cyan,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () => _checkSession(),
                  child: const Text('Reintentar'),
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
                const Icon(Icons.error_outline, color: Colors.white, size: 64),
                const SizedBox(height: 20),
                const Text(
                  'Error de Configuración',
                  style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 20),
                Text(
                  message,
                  style: const TextStyle(color: Colors.white, fontSize: 16),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                const Text(
                  'Verifica que tu archivo .env contenga:',
                  style: TextStyle(color: Colors.white70),
                ),
                const SizedBox(height: 10),
                const Text(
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