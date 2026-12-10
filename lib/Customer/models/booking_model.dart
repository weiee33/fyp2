import 'package:intl/intl.dart';
import '../../shared/localization/app_language.dart';

/// Dates and times returned by the API use the service area's Malaysia time zone.
class CustomerBooking {
  final Map<String, dynamic> data;
  CustomerBooking.fromJson(Map<String, dynamic> json)
    : data = Map.unmodifiable(json);
  String get id => data['booking_id'] as String;
  bool get hasUnreadUpdate => data['has_unread_update'] == true;
  String get providerId => data['provider_id'] as String;
  String get serviceName => data['service_name']?.toString() ?? tr('Service');
  String get providerName =>
      data['business_name']?.toString() ?? tr('Service provider');
  String get status => data['booking_status']?.toString() ?? 'Pending';
  String get date => data['booking_date']?.toString() ?? '';
  String get time =>
      (data['scheduled_time']?.toString() ?? '').split('.').first;
  String get appointmentLabel {
    final day = DateTime.tryParse(date);
    final parts = time.split(':');
    final hour = int.tryParse(parts.first);
    final minute = parts.length > 1 ? parts[1] : '';
    if (day == null || hour == null) return '$date · $time';
    return '${DateFormat.yMMMEd().format(day)} · ${DateFormat.jm().format(DateTime(2000, 1, 1, hour, int.tryParse(minute) ?? 0))}';
  }

  String get address => data['customer_address']?.toString() ?? '';
  double get amount => double.tryParse(data['total_amount'].toString()) ?? 0;
  DateTime? get paymentDeadline {
    final deadline = DateTime.tryParse(
      data['reservation_expires_at']?.toString() ?? '',
    );
    if (deadline != null ||
        hasReceipt ||
        status != 'Confirmed' && status != 'Expired') {
      return deadline;
    }
    final accepted = DateTime.tryParse(data['accepted_at']?.toString() ?? '');
    return accepted?.add(const Duration(minutes: 30));
  }

  bool get paymentWindowExpired =>
      !hasReceipt &&
      (data['reservation_expired'] == true ||
          (paymentDeadline != null &&
              !paymentDeadline!.isAfter(DateTime.now())));
  bool get appointmentPassed {
    final scheduled = DateTime.tryParse(
      data['scheduled_datetime']?.toString() ?? '',
    );
    return scheduled != null && !scheduled.isAfter(DateTime.now());
  }

  bool get needsNewBooking =>
      !hasReceipt &&
      (status == 'Expired' ||
          ((status == 'Pending' || status == 'Confirmed') &&
              (paymentWindowExpired || appointmentPassed)));
  String get displayStatus => needsNewBooking ? 'Expired' : status;
  bool _reached(String stage) => (data['history'] as List? ?? const [])
      .whereType<Map>()
      .any((entry) => entry['status'] == stage);
  bool get serviceStarted =>
      data['started_at'] != null || _reached('In-Progress');
  bool get providerAccepted =>
      status == 'Confirmed' ||
      data['accepted_at'] != null ||
      _reached('Confirmed') ||
      hasReceipt;

  String? get expiryTitle {
    if (status == 'Cancelled') {
      return const {
            'System auto-cancelled: Provider did not accept in time',
            'System auto-cancelled: Provider did not accept in time.',
          }.contains(data['cancellation_reason'])
          ? 'Provider did not confirm in time'
          : null;
    }
    if (displayStatus != 'Expired') return null;
    if (serviceStarted) return 'Service completion overdue';
    if (hasReceipt) return 'Provider did not start the service in time';
    if (providerAccepted && paymentWindowExpired) return 'Payment window ended';
    if (!providerAccepted && appointmentPassed) {
      return 'Provider did not confirm in time';
    }
    return 'Booking expired';
  }

  String? get expiryMessage => switch (expiryTitle) {
    'Service completion overdue' =>
      'The service was started, but completion was not recorded before the booking expired. Contact Help Centre if you need assistance.',
    'Provider did not start the service in time' =>
      'The booking expired before the provider recorded a start. Your payment record is available below. Contact Help Centre for help with this booking.',
    'Payment window ended' =>
      'The payment deadline passed without a verified payment. Choose a new appointment to book again.',
    'Provider did not confirm in time' =>
      'The appointment time passed before the provider confirmed your request. Choose a new appointment to book again.',
    'Booking expired' => 'This appointment is no longer available.',
    _ => null,
  };

  bool get canPay =>
      data['can_pay'] == true &&
      !hasReceipt &&
      !paymentWindowExpired &&
      !appointmentPassed;
  bool get canCancel => data['can_cancel'] == true;
  bool get canReview => data['can_review'] == true;
  bool get hasReview => data['has_review'] == true;
  Map<String, dynamic>? get payment => data['payment'] is Map
      ? Map<String, dynamic>.from(data['payment'] as Map)
      : null;
  String get paymentStatus =>
      payment?['payment_status']?.toString() ?? 'Not paid';
  bool get cancelledAfterPayment =>
      status == 'Cancelled' && paymentStatus == 'Success';
  bool get hasReceipt =>
      paymentStatus == 'Success' || paymentStatus == 'Refunded';
  String get shortId =>
      '#${id.length > 8 ? id.substring(0, 8).toUpperCase() : id.toUpperCase()}';
}

class BookingSlot {
  final String time;
  final String? datetime;
  BookingSlot.fromJson(Map<String, dynamic> json)
    : time = json['scheduled_time'] as String,
      datetime = json['scheduled_datetime'] as String?;
  String get label {
    final parts = time.split(':');
    final hour = int.parse(parts[0]);
    return DateFormat.jm().format(
      DateTime(2000, 1, 1, hour, int.parse(parts[1])),
    );
  }
}

class CheckoutSession {
  final Uri url;
  final bool testMode;
  CheckoutSession._(this.url, this.testMode);
  factory CheckoutSession.fromJson(Map<String, dynamic> json) {
    final url = Uri.tryParse(json['checkout_url']?.toString() ?? '');
    if (url == null ||
        url.scheme != 'https' ||
        url.host != 'checkout.stripe.com' ||
        (url.hasPort && url.port != 443) ||
        url.userInfo.isNotEmpty) {
      throw const FormatException(
        'The payment gateway returned an invalid checkout URL.',
      );
    }
    return CheckoutSession._(url, json['test_mode'] == true);
  }
}
