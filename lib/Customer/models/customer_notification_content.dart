import '../../shared/localization/app_language.dart';

/// Event keys are assigned by the server when the change occurs. A historical
/// suspension stays a warning even after the account is reactivated.
class CustomerNotificationContent {
  static String? supportId(Map<String, dynamic> row) {
    final match = RegExp(
      r'^support/([a-fA-F0-9]{8}(?:-[a-fA-F0-9]{4}){3}-[a-fA-F0-9]{12})$',
    ).firstMatch(row['deep_link']?.toString() ?? '');
    return match?.group(1);
  }

  static String title(Map<String, dynamic> row) {
    final title = row['title']?.toString() ?? 'Notification';
    if (title != 'Refund update') return title;
    return switch (row['message']) {
      'Your refund has been confirmed by Stripe. Check Help Centre for the amount and reference. Your bank may take additional time to credit it.' =>
        'Refund confirmed',
      'Your refund could not be completed. Contact support in Help Centre.' =>
        'Refund failed',
      'Your refund was cancelled. Contact support in Help Centre.' =>
        'Refund cancelled',
      'Your refund is being processed. Follow its progress in Help Centre.' =>
        'Refund processing',
      _ => title,
    };
  }

  static bool isSuspension(Map<String, dynamic> notification) =>
      notification['event_key'] == 'account.suspended';

  static String message(Map<String, dynamic> notification) {
    final source = notification['message']?.toString() ?? '';
    if (isSuspension(notification)) {
      return '${tr('Your account is suspended. Contact Help Centre for support.')}\n$source'
          .trim();
    }
    if (notification['event_key'] == 'account.reactivated') {
      return '${tr('Your account is active now.')}\n$source'.trim();
    }
    if (notification['event_key'] == 'customer.activity') {
      // Each line is fixed application copy. Do not translate arbitrary admin
      // reasons, chat messages or other user-authored content line by line.
      return source.split('\n').map(tr).join('\n');
    }
    return tr(source);
  }
}
