// lib/providers/notification_provider.dart
// State management for FCM push notifications — badge count + notification list.

import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import '../services/backend_case_service.dart';
import '../services/fcm_service.dart';
import '../services/mpda_service.dart';
import '../services/preventive_service.dart';
import '../services/rti_service.dart';

/// Single notification item stored in memory.
class NotificationItem {
  final String title;
  final String body;
  final DateTime timestamp;
  bool isRead;

  NotificationItem({
    required this.title,
    required this.body,
    required this.timestamp,
    this.isRead = false,
  });
}

/// Provider that owns the notification list and badge count.
/// Listens to [FcmService.onForegroundMessage] to auto-add incoming messages.
class NotificationProvider extends ChangeNotifier {
  final List<NotificationItem> _notifications = [];
  StreamSubscription<RemoteMessage>? _fcmSub;

  /// MPDA detention end reminders of the officer's station (from the backend:
  /// shown from one month before the Detention End Date until that date).
  List<Map<String, dynamic>> _detentionReminders = const [];
  Map<String, dynamic> _detentionReminderLabels = const {};
  final Set<String> _seenReminderKeys = {};

  List<Map<String, dynamic>> get detentionReminders => _detentionReminders;

  /// Section label for the reminders list (backend setting).
  String get detentionReminderLabel =>
      _detentionReminderLabels['tab']?.toString() ?? '';

  /// Banner text with {count} / {days} filled in (backend setting).
  String detentionReminderBanner(int days) =>
      (_detentionReminderLabels['banner']?.toString() ?? '')
          .replaceAll('{count}', '${_detentionReminders.length}')
          .replaceAll('{days}', '$days');

  int _detentionReminderDays = 0;
  int get detentionReminderDays => _detentionReminderDays;

  /// RTI due-date reminders of the logged-in officer (from the backend: 30 and
  /// 25 days before the Due Date, then daily; plus manual reminders).
  List<Map<String, dynamic>> _rtiReminders = const [];
  Map<String, dynamic> _rtiReminderLabels = const {};

  List<Map<String, dynamic>> get rtiReminders => _rtiReminders;

  /// Section label for the RTI reminders list (backend setting).
  String get rtiReminderLabel => _rtiReminderLabels['tab']?.toString() ?? '';

  /// Reload the officer's RTI reminders (call on dashboard open); the app then keeps
  /// asking every poll_seconds (a backend setting), like the Preventive reminders.
  Future<void> loadRtiReminders() async {
    final data = await RtiService().fetchReminders();
    final fresh = ((data['results'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    String signature(List<Map<String, dynamic>> list) =>
        list.map((r) => '${r['id']}:${r['unread']}').join(',');
    final changed = signature(fresh) != signature(_rtiReminders);
    _rtiReminders = fresh;
    _rtiReminderLabels =
        Map<String, dynamic>.from((data['labels'] as Map?) ?? const {});
    _startPolling(int.tryParse('${data['poll_seconds'] ?? ''}') ?? 0);
    if (changed) notifyListeners();
  }

  // One timer asks for every reminder list again, so a new reminder shows up
  // without reopening a screen. The interval comes from the backend settings.
  Timer? _poll;
  int _pollSeconds = 0;

  void _startPolling(int seconds) {
    if (seconds <= 0) return;
    if (_poll != null && (_pollSeconds > 0 && _pollSeconds <= seconds)) return;
    _pollSeconds = seconds;
    _poll?.cancel();
    _poll = Timer.periodic(Duration(seconds: seconds), (_) {
      loadRtiReminders();
      loadPreventiveReminders();
    });
  }

  /// Preventive reminders of the logged-in officer (from the backend): the ones the
  /// Remind button and the scheduled command sent them. The app asks again every
  /// poll_seconds (a backend setting), so a new reminder shows without reopening a screen.
  List<Map<String, dynamic>> _preventiveReminders = const [];
  Map<String, dynamic> _preventiveReminderLabels = const {};

  List<Map<String, dynamic>> get preventiveReminders => _preventiveReminders;

  /// Section label for the Preventive reminders list (backend setting).
  String get preventiveReminderLabel =>
      _preventiveReminderLabels['tab']?.toString() ?? '';

  /// Reload the officer's Preventive reminders (call on dashboard open); then keep
  /// asking every poll_seconds.
  Future<void> loadPreventiveReminders() async {
    final data = await PreventiveService().fetchReminders();
    final fresh = ((data['results'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    String signature(List<Map<String, dynamic>> list) =>
        list.map((r) => '${r['id']}:${r['unread']}').join(',');
    final changed = signature(fresh) != signature(_preventiveReminders);
    _preventiveReminders = fresh;
    _preventiveReminderLabels =
        Map<String, dynamic>.from((data['labels'] as Map?) ?? const {});
    _startPolling(int.tryParse('${data['poll_seconds'] ?? ''}') ?? 0);
    if (changed) notifyListeners();
  }

  /// Case reminders sent to the logged-in officer by a senior officer
  /// ("Remind to IO" on Disposal, NAFIS reminders, ...).
  List<Map<String, dynamic>> _caseReminders = const [];

  List<Map<String, dynamic>> get caseReminders => _caseReminders;

  Timer? _caseReminderPoll;

  /// Keep the case reminders fresh while the app is open, so a reminder a
  /// senior sends now shows without reopening the dashboard. Safe to call
  /// more than once.
  void startCaseReminderPolling({
    Duration every = const Duration(seconds: 60),
  }) {
    if (_caseReminderPoll != null) return;
    _caseReminderPoll = Timer.periodic(every, (_) => loadCaseReminders());
  }

  /// Stop polling and forget the reminders (call on logout).
  void stopCaseReminderPolling() {
    _caseReminderPoll?.cancel();
    _caseReminderPoll = null;
    _caseReminders = const [];
    notifyListeners();
  }

  /// Reload the officer's case reminders (call on dashboard open).
  Future<void> loadCaseReminders() async {
    final data = await BackendCaseService().fetchMyCaseReminders();
    _caseReminders = ((data['results'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    notifyListeners();
  }

  // A reminder counts as new again every day until the end date
  String _reminderKey(Map r) {
    // Broadcasts stay listed for days; once seen they are not new again
    if (r['kind'] == 'broadcast') return '${r['id']}';
    final now = DateTime.now();
    return '${r['id']}@${now.year}-${now.month}-${now.day}';
  }

  /// Reload the station's detention reminders (call on dashboard / MPDA open).
  Future<void> loadDetentionReminders() async {
    final data = await MpdaService().fetchDetentionReminders();
    _detentionReminders = ((data['results'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    _detentionReminderLabels =
        Map<String, dynamic>.from((data['labels'] as Map?) ?? const {});
    _detentionReminderDays = int.tryParse('${data['days'] ?? ''}') ?? 0;
    notifyListeners();
  }

  /// All stored notifications, newest first.
  List<NotificationItem> get notifications =>
      List.unmodifiable(_notifications.reversed);

  /// Number of unread notifications (displayed as the badge count).
  int get unreadCount =>
      _notifications.where((n) => !n.isRead).length +
      _detentionReminders
          .where((r) => !_seenReminderKeys.contains(_reminderKey(r)))
          .length +
      _rtiReminders
          .where((r) => r['kind'] == 'manual'
              ? r['unread'] == true
              : !_seenReminderKeys.contains(_reminderKey(r)))
          .length +
      _preventiveReminders.where((r) => r['unread'] == true).length +
      _caseReminders
          .where((r) => !_seenReminderKeys.contains(_reminderKey(r)))
          .length;

  /// Start listening to the FCM foreground stream.
  /// Call this once from main.dart after FcmService.initialize().
  void startListening() {
    _fcmSub?.cancel();
    _fcmSub = FcmService().onForegroundMessage.listen(_handleMessage);
  }

  void _handleMessage(RemoteMessage message) {
    final notification = message.notification;
    final title =
        notification?.title ?? message.data['title'] ?? 'Notification';
    final body = notification?.body ?? message.data['body'] ?? '';

    addNotification(title: title, body: body);
  }

  /// Manually add a notification (also used by background handler if needed).
  void addNotification({required String title, required String body}) {
    _notifications.add(
      NotificationItem(title: title, body: body, timestamp: DateTime.now()),
    );
    notifyListeners();
  }

  /// Mark all notifications as read — resets the badge count to 0.
  void clearBadge() {
    for (final n in _notifications) {
      n.isRead = true;
    }
    _seenReminderKeys.addAll(_detentionReminders.map(_reminderKey));
    _seenReminderKeys.addAll(_rtiReminders.map(_reminderKey));
    _seenReminderKeys.addAll(_caseReminders.map(_reminderKey));
    if (_caseReminders.isNotEmpty) {
      BackendCaseService().markCaseRemindersSeen();
    }
    // Reading RTI reminders clears the bell only: a manual reminder stays listed
    // while its application is unanswered (the backend decides)
    if (_rtiReminders
        .any((r) => r['kind'] == 'manual' && r['unread'] == true)) {
      RtiService().markRemindersSeen();
      _rtiReminders = [
        for (final r in _rtiReminders)
          r['kind'] == 'manual' ? {...r, 'unread': false} : r,
      ];
    }
    if (_detentionReminders.any((r) => r['kind'] == 'manual')) {
      MpdaService().markRemindersSeen();
    }
    // Reading Preventive reminders clears the bell only: they stay in the list
    // while their case is pending (the backend decides)
    if (_preventiveReminders.any((r) => r['unread'] == true)) {
      PreventiveService().markRemindersSeen();
      _preventiveReminders = [
        for (final r in _preventiveReminders) {...r, 'unread': false},
      ];
    }
    notifyListeners();
  }

  /// Remove all stored notifications.
  void clearAll() {
    _notifications.clear();
    notifyListeners();
  }

  @override
  void dispose() {
    _poll?.cancel();
    _fcmSub?.cancel();
    _caseReminderPoll?.cancel();
    super.dispose();
  }
}
