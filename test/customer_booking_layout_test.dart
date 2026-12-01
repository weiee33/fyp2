import 'package:flutter/material.dart';
import 'package:fyp2/Customer/widgets/booking_section.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'dart:io';
import 'dart:typed_data';
import 'package:fyp2/Customer/services/customer_address_service.dart';
import 'package:fyp2/Customer/services/customer_transaction_service.dart';
import 'package:fyp2/Customer/screens/booking/customer_booking_form_screen.dart';
import 'package:fyp2/Customer/screens/booking/customer_booking_detail_screen.dart';
import 'customer_accounts_chat_test.dart' as capture;
import 'customer_workflow_test.dart' as fixtures;

class Addresses extends CustomerAddressService {
  Addresses()
    : super(
        client: SupabaseClient(
          'https://fixture.invalid',
          'fixture',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        ),
      );
  @override
  Future<List<Map<String, dynamic>>> getSavedAddresses() async => [
    {
      'address_id': 'address',
      'label': 'Home',
      'address_line': 'Jalan Bestari 23',
      'city': 'Jenjarom',
    },
  ];
}

void main() {
  setUpAll(() async {
    const root = String.fromEnvironment('FLUTTER_FONT_ROOT');
    if (root.isNotEmpty) {
      for (final entry in {
        'Roboto': 'roboto-regular.ttf',
        'MaterialIcons': 'materialicons-regular.otf',
      }.entries) {
        final loader = FontLoader(entry.key)
          ..addFont(
            File(
              '$root/${entry.value}',
            ).readAsBytes().then((b) => ByteData.sublistView(b)),
          );
        await loader.load();
      }
    }
  });
  testWidgets(
    'cancellation stays usable with a keyboard and submits only after confirmation',
    (t) async {
      capture.pixel(t);
      t.view.physicalSize = const Size(320, 720);
      t.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      addTearDown(t.view.resetViewInsets);
      final data = fixtures.booking();
      final cancellations = <Map<String, dynamic>>[];
      await t.pumpWidget(
        capture.app(
          CustomerBookingDetailScreen(
            bookingId: data['booking_id'],
            transactions: CustomerTransactionService(
              rpc: (name, params) async {
                if (name == 'customer_cancel_booking') {
                  cancellations.add(params);
                  return fixtures.booking(status: 'Cancelled');
                }
                return data;
              },
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.scrollUntilVisible(
        find.text('Cancel Booking'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await t.pumpAndSettle();
      await t.ensureVisible(
        find.widgetWithText(OutlinedButton, 'Cancel Booking'),
      );
      await t.pumpAndSettle();
      expect(find.text('Cancel Booking').hitTestable(), findsOneWidget);
      await t.tap(find.text('Cancel Booking'));
      await t.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      await capture.proof(t, 'buttons-cancel-booking');
      await t.enterText(find.byType(TextField), 'Plans changed');
      t.view.viewInsets = const FakeViewPadding(bottom: 260);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await t.tap(find.text('Keep booking'));
      await t.pumpAndSettle();
      expect(cancellations, isEmpty);
      t.view.resetViewInsets();
      await t.pumpAndSettle();
      await t.scrollUntilVisible(
        find.text('Cancel Booking'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await t.pumpAndSettle();
      await t.tap(find.text('Cancel Booking'));
      await t.pumpAndSettle();
      await t.enterText(
        find.byType(TextField),
        '  Appointment no longer needed  ',
      );
      await t.tap(find.widgetWithText(FilledButton, 'Cancel Booking'));
      await t.pumpAndSettle();
      expect(cancellations.single['p_reason'], 'Appointment no longer needed');
      expect(cancellations.single['p_booking_id'], data['booking_id']);
      await t.tap(find.text('OK'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    },
  );
  for (final width in [360.0, 393.0]) {
    testWidgets(
      'booking form remains usable at $width with keyboard and no slots',
      (t) async {
        capture.pixel(t);
        t.view.physicalSize = Size(width, 808);
        final transactions = CustomerTransactionService(
          rpc: (_, params) async => <dynamic>[],
        );
        await t.pumpWidget(
          capture.app(
            CustomerBookingFormScreen(
              serviceData: {
                'service_id': 'service',
                'service_name': 'Fix Leaking Faucet',
                'base_price': 50,
              },
              providerData: {'business_name': 'Local Plumbing'},
              addresses: Addresses(),
              transactions: transactions,
            ),
          ),
        );
        await t.pumpAndSettle();
        await capture.proof(t, 'booking-form-$width');
        expect(
          t
              .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Create booking'),
              )
              .onPressed,
          isNull,
        );
        await t.scrollUntilVisible(
          find.text('Choose another date'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await t.pumpAndSettle();
        await t.tap(find.text('Choose another date'));
        await t.pumpAndSettle();
        expect(find.byType(DatePickerDialog), findsOneWidget);
        await t.tap(find.text('Cancel'));
        await t.pumpAndSettle();
        await t.scrollUntilVisible(
          find.byType(TextField),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await t.pumpAndSettle();
        await t.enterText(
          find.byType(TextField),
          'Please call when you arrive.',
        );
        t.view.viewInsets = const FakeViewPadding(bottom: 280);
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        t.view.resetViewInsets();
      },
    );
  }
  for (final (status, paid, extra, expected) in [
    (
      'Expired',
      true,
      <String, dynamic>{},
      'Provider did not start the service in time',
    ),
    (
      'Expired',
      true,
      <String, dynamic>{
        'history': [
          {'status': 'In-Progress'},
        ],
      },
      'Service completion overdue',
    ),
    (
      'Cancelled',
      false,
      <String, dynamic>{
        'cancellation_reason':
            'System auto-cancelled: Provider did not accept in time',
      },
      'Provider did not confirm in time',
    ),
  ]) {
    testWidgets('booking details explain $expected', (t) async {
      capture.pixel(t);
      final data = fixtures.booking(status: status, paid: paid)..addAll(extra);
      await t.pumpWidget(
        capture.app(
          CustomerBookingDetailScreen(
            bookingId: data['booking_id'],
            transactions: CustomerTransactionService(rpc: (_, p) async => data),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text(expected), findsWidgets);
      expect(find.text('Continue to payment'), findsNothing);
    });
  }
  for (final expired in [false, true]) {
    testWidgets('booking detail visual state expired=$expired', (t) async {
      capture.pixel(t);
      final appointment = DateTime.now().toUtc().add(const Duration(days: 2));
      final data = fixtures.booking(status: 'Confirmed')
        ..['booking_date'] = appointment.toIso8601String().split('T').first
        ..['scheduled_datetime'] = appointment.toIso8601String()
        ..['reservation_expires_at'] = DateTime.now()
            .add(Duration(minutes: expired ? -1 : 30))
            .toUtc()
            .toIso8601String();
      await t.pumpWidget(
        capture.app(
          CustomerBookingDetailScreen(
            bookingId: data['booking_id'],
            transactions: CustomerTransactionService(rpc: (_, p) async => data),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(
        find.text(
          expired ? 'Payment window ended' : 'Provider accepted your booking',
        ),
        findsWidgets,
      );
      await capture.proof(t, expired ? 'booking-expired' : 'booking-pay');
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    });
  }
  testWidgets(
    'paid cancellation highlights the cancellation and keeps the payment record',
    (t) async {
      capture.pixel(t);
      final data = fixtures.booking(status: 'Cancelled', paid: true);
      await t.pumpWidget(
        capture.app(
          CustomerBookingDetailScreen(
            bookingId: data['booking_id'],
            transactions: CustomerTransactionService(rpc: (_, _) async => data),
          ),
        ),
      );
      await t.pumpAndSettle();
      final message = find.text(
        'Payment received. Check your support request for refund updates.',
      );
      final section = t.widget<BookingSection>(
        find.ancestor(of: message, matching: find.byType(BookingSection)),
      );
      expect(section.title, 'Booking cancelled');
      expect(section.icon, isNull);
      expect(section.accentColor, const Color(0xFFB42318));
      expect(find.text('Paid'), findsWidgets);
      await t.pumpWidget(const SizedBox());
    },
  );
}
