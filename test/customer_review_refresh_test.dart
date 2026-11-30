import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fyp2/Customer/screens/review/customer_my_reviews_screen.dart';
import 'package:fyp2/Customer/services/customer_review_service.dart';

void main() {
  testWidgets('successful submission refreshes the mounted My Reviews tab', (
    tester,
  ) async {
    final rows = <Map<String, dynamic>>[];
    final service = CustomerReviewService(
      rpc: (name, params) async {
        if (name == 'customer_review_queue') return [];
        if (name == 'customer_my_reviews') return List.of(rows);
        if (name == 'customer_submit_review') {
          rows.add({
            'review_comment': params['p_comment'],
            'rating_score': params['p_rating'],
          });
          return null;
        }
        throw StateError(name);
      },
    );
    await tester.pumpWidget(
      MaterialApp(home: CustomerMyReviewsScreen(service: service)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('My Reviews'));
    await tester.pumpAndSettle();
    expect(find.text('No reviews yet.'), findsOneWidget);
    await service.submitReview(
      bookingId: 'booking',
      ratingScore: 4,
      comment: 'Fixture review',
    );
    await tester.pumpAndSettle();
    expect(find.text('Fixture review'), findsOneWidget);
    expect(find.text('No reviews yet.'), findsNothing);
  });
}
