//lib/services/supabase_service.dart
import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:geolocator/geolocator.dart';
import '../models/totp_notification.dart';

/// Estructuras mínimas para interoperar con tu backend
class Operator {
  final int id;
  final String username;
  final String name;
  final bool isActive;
  final String? lastLogin;
  final String? passwordHash;

  Operator({
    required this.id,
    required this.username,
    required this.name,
    required this.isActive,
    this.lastLogin,
    this.passwordHash,
  });

  /// Compatibilidad con código que espera el getter `password_hash`
  String get password_hash => passwordHash ?? '';

  factory Operator.fromMap(Map<String, dynamic> m) {
    return Operator(
      id: m['id'] as int,
      username: (m['username'] ?? '') as String,
      name: (m['name'] ?? '') as String,
      isActive: (m['is_active'] ?? false) as bool,
      lastLogin: m['last_login'] as String?,
      passwordHash: m['password_hash'] as String?,
    );
  }
}

class OperatorSession {
  final String token;
  final int id;
  final DateTime expiresAt;
  final int operatorId; // 🆕 Agregamos el operatorId

  OperatorSession({
    required this.token,
    required this.id,
    required this.expiresAt,
    required this.operatorId, // 🆕
  });

  factory OperatorSession.fromMap(Map<String, dynamic> m) {
    try {
      // Validar campos requeridos
      if (m['id'] == null) throw ArgumentError('El campo id es requerido');
      if (m['token'] == null)
        throw ArgumentError('El campo token es requerido');
      if (m['operator_id'] == null)
        throw ArgumentError('El campo operator_id es requerido');
      if (m['expires_at'] == null)
        throw ArgumentError('El campo expires_at es requerido');

      return OperatorSession(
        token: m['token'] as String,
        id: (m['id'] is int)
            ? m['id'] as int
            : int.tryParse(m['id'].toString()) ?? 0,
        expiresAt: DateTime.parse(m['expires_at'] as String),
        operatorId: (m['operator_id'] is int)
            ? m['operator_id'] as int
            : int.tryParse(m['operator_id'].toString()) ?? 0,
      );
    } catch (e) {
      print('❌ Error parsing OperatorSession: $e');
      print('📋 Data received: $m');
      rethrow;
    }
  }

  Map<String, dynamic> toJson() => {
        'token': token,
        'id': id,
        'expires_at': expiresAt.toIso8601String(),
        'operator_id': operatorId, // 🆕
      };

  static OperatorSession? fromJsonString(String? s) {
    if (s == null || s.isEmpty) return null;
    try {
      final m = json.decode(s) as Map<String, dynamic>;
      return OperatorSession(
        token: m['token'] as String,
        id: m['id'] as int,
        expiresAt: DateTime.parse(m['expires_at'] as String),
        operatorId: m['operator_id'] as int, // 🆕
      );
    } catch (e) {
      print('❌ Error parseando sesión: $e');
      return null;
    }
  }
}

/// Respuesta de login móvil
class MobileAuthResponse {
  final bool success;
  final String? error;
  final Operator? operatorUser;
  final OperatorSession? session;
  final String? token;

  MobileAuthResponse({
    required this.success,
    this.error,
    this.operatorUser,
    this.session,
    this.token,
  });
}

class SupabaseService {
  SupabaseClient get client => Supabase.instance.client;

  static const _kSecureSessionKey = 'operator_session';
  final FlutterSecureStorage _secure = const FlutterSecureStorage();

  static Future<void> initialize({
    required String supabaseUrl,
    required String supabaseAnonKey,
  }) async {
    await Supabase.initialize(
      url: supabaseUrl,
      anonKey: supabaseAnonKey,
      authOptions: const FlutterAuthClientOptions(
        autoRefreshToken: true,
        detectSessionInUri: true,
      ),
    );
  }

  /// Login de operario con soporte para TOTP
  Future<MobileAuthResponse> operatorLogin({
    required String username,
    required String password,
  }) async {
    try {
      print('🔐 Intentando login para usuario: $username');

      // 1) Buscar operario
      final operatorRes = await client
          .from('operators')
          .select()
          .ilike('username', username)
          .eq('is_active', true)
          .single()
          .timeout(const Duration(seconds: 15));

      if (operatorRes == null) {
        print('❌ Operario no encontrado o inactivo');
        return MobileAuthResponse(
            success: false, error: 'Usuario no encontrado o inactivo');
      }

      final op = Operator.fromMap(operatorRes);
      print('✅ Operario encontrado: ${op.name} (ID: ${op.id})');

      // 2) Verificar contraseña
      dynamic loginResult;
      try {
        loginResult = await client.rpc('operator_login_password_only', params: {
          'operator_id': op.id,
          'password_input': password,
        }).timeout(const Duration(seconds: 15));
      } catch (e) {
        print('❌ Error en RPC login_password_only: $e');
        // Fallback: verificación manual
        if (op.passwordHash != null && op.passwordHash!.isNotEmpty) {
          final manualVerify =
              await _manualPasswordVerify(password, op.passwordHash!);
          if (!manualVerify) {
            return MobileAuthResponse(
                success: false, error: 'Usuario o contraseña inválidos');
          }
          loginResult = true;
        } else {
          return MobileAuthResponse(
              success: false, error: 'Error de configuración del usuario');
        }
      }

      print('🔑 Resultado verificación contraseña: $loginResult');

      if (loginResult == null || loginResult == false) {
        return MobileAuthResponse(
            success: false, error: 'Usuario o contraseña inválidos');
      }

      // 3) Actualizar last_login
      await client
          .from('operators')
          .update({'last_login': DateTime.now().toUtc().toIso8601String()}).eq(
              'id', op.id);

      // 4) Crear sesión
      final expiresAt = DateTime.now()
          .add(const Duration(hours: 24))
          .toUtc()
          .toIso8601String();

      try {
        final sessionResponse = await client
            .from('operator_sessions')
            .insert({
              'operator_id': op.id,
              'device_info': _getDeviceInfo(),
              'expires_at': expiresAt,
              'is_active': true,
            })
            .select()
            .single()
            .timeout(const Duration(seconds: 15));

        print('✅ Respuesta de creación de sesión: $sessionResponse');

        // Mapear la respuesta de la tabla a la estructura esperada
        final sessionMap = {
          'token': sessionResponse['token'] as String,
          'id': sessionResponse['id'] as int,
          'operator_id': sessionResponse['operator_id'] as int,
          'expires_at': sessionResponse['expires_at'] as String,
        };

        // Validar campos requeridos
        if (sessionMap['id'] == null ||
            sessionMap['token'] == null ||
            sessionMap['operator_id'] == null ||
            sessionMap['expires_at'] == null) {
          print('❌ Campos faltantes en la respuesta de sesión: $sessionMap');
          return MobileAuthResponse(
              success: false,
              error: 'Error creando sesión: campos incompletos');
        }

        final sess = OperatorSession.fromMap(sessionMap);
        print('✅ Sesión creada en Supabase: ${sess.token}');

        // 5) Guardar sesión segura localmente
        final sessionJson = json.encode(sess.toJson());
        print('💾 Guardando sesión en SecureStorage: $sessionJson');

        await _secure.write(key: _kSecureSessionKey, value: sessionJson);

        // 6) Verificar que se guardó correctamente
        final savedSession = await _secure.read(key: _kSecureSessionKey);
        print('✅ Sesión guardada verificada: ${savedSession != null}');

        // 7) Registrar el login en operator_access_logs
        await _registerLoginAccess(op.id);

        print('✅ Login exitoso para: ${op.name}');
        return MobileAuthResponse(
          success: true,
          operatorUser: op,
          session: sess,
          token: sess.token,
        );
      } catch (e) {
        print('❌ Error creando sesión: $e');
        return MobileAuthResponse(
            success: false, error: 'Error creando sesión: $e');
      }
    } catch (e) {
      print('❌ Error creando sesión: $e');
      return MobileAuthResponse(
          success: false, error: 'Error creando sesión: $e');
    }
  }

  // 🆕 Registrar el login en operator_access_logs
  Future<void> _registerLoginAccess(int operatorId) async {
    try {
      await client.from('operator_access_logs').insert({
        'operator_id': operatorId,
        'device_id': null, // No hay dispositivo en el login
        'access_code': null, // No hay código en el login
        'access_type': 'LOGIN',
        'validation_result': true,
        'access_timestamp': DateTime.now().toUtc().toIso8601String(),
        'device_response': 'Inicio de sesión en la aplicación móvil exitoso',
        'notes': 'El operador inició sesión a través de la aplicación móvil.',
      });
      print('✅ Login registrado en operator_access_logs');
    } catch (e) {
      print('❌ Error registrando login: $e');
    }
  }

  Future<Map<String, dynamic>> getAuthMethods(String username) async {
    try {
      final operatorRes = await client
          .from('operators')
          .select()
          .ilike('username', username)
          .eq('is_active', true)
          .single();

      final op = Operator.fromMap(operatorRes);

      // 🔧 CORRECCIÓN: operators_totp_secrets -> operator_totp_secrets
      final totpSecret = await client
          .from('operator_totp_secrets') // ← Corregido (sin 's' en operators)
          .select()
          .eq('operator_id', op.id)
          .eq('is_active', true)
          .maybeSingle();

      return {
        'operator': op,
        'has_password': op.passwordHash != null && op.passwordHash!.isNotEmpty,
        'has_totp': totpSecret != null,
      };
    } catch (e) {
      print('❌ Error obteniendo métodos de auth: $e');

      try {
        final operatorRes = await client
            .from('operators')
            .select()
            .ilike('username', username)
            .eq('is_active', true)
            .single();

        final op = Operator.fromMap(operatorRes);

        return {
          'operator': op,
          'has_password':
              op.passwordHash != null && op.passwordHash!.isNotEmpty,
          'has_totp': false,
        };
      } catch (fallbackError) {
        print('Error en fallback: $fallbackError');
        rethrow;
      }
    }
  }

  Future<void> diagnoseLogin(String username, String password) async {
    try {
      print('🔍 DIAGNÓSTICO para usuario: $username');

      final operatorRes = await client
          .from('operators')
          .select()
          .ilike('username', username)
          .eq('is_active', true)
          .single();

      final op = Operator.fromMap(operatorRes);

      final diagnosis = await client.rpc('diagnose_operator_login', params: {
        'operator_id': op.id,
        'password_input': password,
      }).single();

      print('🔍 Resultado diagnóstico: $diagnosis');
    } catch (e) {
      print('❌ Error en diagnóstico: $e');
    }
  }

  /// Verificación manual de contraseña (fallback)
  Future<bool> _manualPasswordVerify(
      String inputPassword, String storedHash) async {
    try {
      final inputHash = await _hashPassword(inputPassword);
      print('🔍 Comparando hashes:');
      print('   Input: $inputHash');
      print('   Stored: $storedHash');
      print('   Coinciden: ${inputHash == storedHash}');

      return inputHash == storedHash;
    } catch (e) {
      print('❌ Error en verificación manual: $e');
      return false;
    }
  }

  /// Hash SHA-256
  Future<String> _hashPassword(String password) async {
    final bytes = utf8.encode(password);
    final digest = sha256.convert(bytes);
    return _bytesToHex(digest.bytes);
  }

  String _bytesToHex(List<int> bytes) {
    return bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join('');
  }

  String _getDeviceInfo() {
    return '${defaultTargetPlatform.name}-${DateTime.now().millisecondsSinceEpoch}';
  }

  Future<Operator?> validateSession() async {
    try {
      // 1) Leer sesión de SecureStorage
      final saved = await _secure.read(key: _kSecureSessionKey);
      if (saved == null) {
        print('❌ No hay sesión guardada en SecureStorage');
        return null;
      }

      print('🔍 Sesión encontrada en SecureStorage: $saved');

      // 2) Parsear sesión
      final session = OperatorSession.fromJsonString(saved);
      if (session == null) {
        print('❌ No se pudo parsear la sesión');
        return null;
      }

      // 3) Verificar expiración local
      if (DateTime.now().isAfter(session.expiresAt)) {
        print('❌ Sesión expirada localmente');
        await logout();
        return null;
      }

      print('🔍 Validando sesión con token: ${session.token}');

      // 4) Verificar sesión en Supabase
      final sessionResponse = await client
          .from('operator_sessions')
          .select('operator_id, is_active, expires_at')
          .eq('token', session.token)
          .eq('is_active', true)
          .maybeSingle();

      if (sessionResponse == null) {
        print('❌ Sesión no encontrada o inactiva en Supabase');
        await logout();
        return null;
      }

      // 5) Verificar expiración en DB
      final expiresAt = DateTime.parse(sessionResponse['expires_at'] as String);
      if (DateTime.now().isAfter(expiresAt)) {
        print('❌ Sesión expirada en base de datos');
        await logout();
        return null;
      }

      // 6) Obtener operario usando el operatorId de la sesión (no del response)
      final operatorId =
          session.operatorId; // 🆕 Usar el operatorId de la sesión guardada
      print('🔍 Obteniendo operario con ID: $operatorId');

      final operatorResponse = await client
          .from('operators')
          .select()
          .eq('id', operatorId)
          .eq('is_active', true)
          .maybeSingle();

      if (operatorResponse == null) {
        print('❌ Operario no encontrado o inactivo');
        await logout();
        return null;
      }

      // 7) Actualizar last_activity
      await client
          .from('operator_sessions')
          .update({'last_activity': DateTime.now().toIso8601String()}).eq(
              'token', session.token);

      final operator = Operator.fromMap(operatorResponse);
      print(
          '✅ Sesión validada - Operario: ${operator.name} (ID: ${operator.id})');

      return operator;
    } catch (e) {
      print('❌ Error en validateSession: $e');
      return null;
    }
  }

  Future<void> invalidateSessionOnBackground() async {
    try {
      final saved = await _secure.read(key: _kSecureSessionKey);
      final session = OperatorSession.fromJsonString(saved);

      if (session != null) {
        await client.from('operator_sessions').update({
          'is_active': false,
          'last_activity': DateTime.now().toIso8601String()
        }).eq('token', session.token);
        print("Sesion invalidad por background");
      }

      await _secure.delete(key: _kSecureSessionKey);
      print("Sesion local eliminada");
    } catch (e) {
      print("Error invalidando sesion: $e");
    }
  }

  /// Cerrar sesión local y remota
  Future<void> logout() async {
    try {
      final saved = await _secure.read(key: _kSecureSessionKey);
      final session = OperatorSession.fromJsonString(saved);
      if (session != null) {
        await client
            .from('operator_sessions')
            .update({'is_active': false}).eq('token', session.token);
        print('Sesión desactivada en Supabase');

        await client.from('operator_access_logs').insert({
          'operator_id': session.operatorId,
          'device_id': null,
          'access_code': null,
          'access_type': 'LOGOUT',
          'validation_result': true,
          'access_timestamp': DateTime.now().toUtc().toIso8601String(),
          'device_response': 'Usuario desconectado',
          'notes': 'Operador desconectado de la aplicación móvil',
        });
        print('Logout registrado en operator_access_logs');
      }
    } catch (e) {
      print('Error desactivando sesión: $e');
    }
    await _secure.delete(key: _kSecureSessionKey);
    print('Sesión eliminada de SecureStorage');
  }

  // ============ MÉTODOS DE NOTIFICACIONES TOTP ============

  Stream<List<TOTPNotification>> getTOTPNotificationsStream() {
    return client
        .from('totp_notifications')
        .stream(primaryKey: ['id'])
        .order('created_at', ascending: false)
        .map((list) => list
            .where((item) {
              final expiresAt = DateTime.parse(item['expires_at'] as String);
              return expiresAt.isAfter(DateTime.now());
            })
            .map((item) => TOTPNotification.fromJson(item))
            .toList());
  }

  Future<void> cleanupExpiredNotifications() async {
    final now = DateTime.now().toUtc().toIso8601String();

    try {
      await client.from('totp_notifications').delete().lt('expires_at', now);
      print('✅ Notificaciones expiradas eliminadas');
    } catch (e) {
      print('❌ Error limpiando notificaciones expiradas: $e');
    }
  }

  Future<void> registerAccess({
    required int operatorId,
    required String deviceLogicalId,
    required String accessCode,
    required String accessType,
    required bool validationResult,
    double? latitude,
    double? longitude,
    String? referenceNumber,
  }) async {
    try {
      print('📝 Registrando acceso en Supabase...');
      print('   Operador ID: $operatorId');
      print('   Dispositivo (lógico): $deviceLogicalId');
      print('   Código: $accessCode');
      print('   Tipo: $accessType');
      print('   Resultado: $validationResult');

      // Obtener ubicación actual
      Position? position;
      try {
        position = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.best,
        );
        print(
            '📍 Ubicación obtenida: ${position.latitude}, ${position.longitude}');
      } catch (e) {
        print('⚠️ No se pudo obtener ubicación: $e');
      }

      // Buscar el ID primario del dispositivo
      final deviceResponse = await client
          .from('devices')
          .select('id')
          .eq('device_id', deviceLogicalId)
          .single();

      if (deviceResponse == null) {
        print('❌ Dispositivo no encontrado con ID lógico: $deviceLogicalId');
        return;
      }

      final deviceId = deviceResponse['id'] as int;
      print('✅ ID primario del dispositivo: $deviceId');

      // Registrar en operator_access_logs con ubicación
      await client.from('operator_access_logs').insert({
        'operator_id': operatorId,
        'device_id': deviceId,
        'access_code': accessCode,
        'access_type': accessType,
        'validation_result': validationResult,
        'latitude': position?.latitude,
        'longitude': position?.longitude,
        'reference_number': referenceNumber,
        'access_timestamp': DateTime.now().toUtc().toIso8601String(),
        'device_response':
            validationResult ? 'Acceso concedido' : 'Acceso denegado',
        'notes': 'Acceso a la aplicación móvil con datos de ubicación',
      });

      print('✅ Acceso registrado en operator_access_logs');

      // Registrar en key_requests (compatibilidad)
      await client.from('key_requests').insert({
        'device_id': deviceId,
        'request_type': accessType == 'EMERGENCY' ? 'EMERGENCY' : 'NORMAL',
        'timestamp': DateTime.now().millisecondsSinceEpoch ~/ 1000,
        'reference_number': referenceNumber,
        'generated_code': accessCode,
        'success': validationResult,
        'requested_by': operatorId,
      });

      print('✅ Key request registrado');
    } catch (e) {
      print('❌ Error registrando acceso: $e');
    }
  }

  Future<void> markNotificationAsRead(int notificationId) async {
    await client.from('totp_notifications').update({
      'is_read': true,
      'read_at': DateTime.now().toIso8601String()
    }).eq('id', notificationId);
  }

  Future<void> markAllNotificationsAsRead() async {
    final now = DateTime.now().toUtc().toIso8601String();
    await client
        .from('totp_notifications')
        .update({'is_read': true, 'read_at': now}).eq('is_read', false);
  }

  Future<List<TOTPNotification>> getUnreadNotifications() async {
    final now = DateTime.now().toUtc().toIso8601String();
    final response = await client
        .from('totp_notifications')
        .select()
        .eq('is_read', false)
        .gt('expires_at', now)
        .order('created_at', ascending: false);

    return response.map((item) => TOTPNotification.fromJson(item)).toList();
  }
}

extension on TargetPlatform {
  String get name {
    switch (this) {
      case TargetPlatform.android:
        return 'android';
      case TargetPlatform.iOS:
        return 'ios';
      case TargetPlatform.fuchsia:
        return 'fuchsia';
      case TargetPlatform.macOS:
        return 'macos';
      case TargetPlatform.windows:
        return 'windows';
      case TargetPlatform.linux:
        return 'linux';
    }
  }
}
