/* import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/totp_notification.dart';

class NotificationService {
  final SupabaseClient _supabase;

  NotificationService() : _supabase = Supabase.instance.client;

  Stream<List<TOTPNotification>> getTOTPNotificationsStream() {
    return _supabase
        .from('totp_notifications')
        .stream(primaryKey: ['id'])
        .order('created_at', ascending: false)
        .map((list) => list.map((item) => TOTPNotification.fromJson(item)).toList());
  }

  Future<void> markNotificationAsRead(int notificationId) async {
    await _supabase
        .from('totp_notifications')
        .update({'is_read': true, 'read_at': DateTime.now().toIso8601String()})
        .eq('id', notificationId);
  }

  Future<List<TOTPNotification>> getUnreadNotifications() async {
    final response = await _supabase
        .from('totp_notifications')
        .select()
        .eq('is_read', false)
        .order('created_at', ascending: false);
    
    return response.map((item) => TOTPNotification.fromJson(item)).toList();
  }
} */