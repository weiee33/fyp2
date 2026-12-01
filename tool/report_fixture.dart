import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:fyp2/Customer/core/customer_theme.dart';
import 'package:fyp2/Customer/services/customer_review_service.dart';
import 'package:fyp2/Customer/services/customer_transaction_service.dart';
import 'package:fyp2/Customer/services/customer_browsing_service.dart';
import 'package:fyp2/Customer/models/service_item.dart';
import 'package:fyp2/Customer/screens/review/customer_my_reviews_screen.dart';
import 'package:fyp2/Customer/screens/browsing/customer_provider_detail_screen.dart';
import 'package:fyp2/Customer/screens/browsing/customer_service_list_screen.dart';

class Catalogue extends CustomerBrowsingService {
  Catalogue()
    : super(
        client: SupabaseClient(
          'https://fixture.invalid',
          'fixture',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        ),
      );
  bool cancelled = false;
  Map<String, dynamic> service(int i) => {
    'service_id': 'service$i',
    'provider_id': 'provider',
    'category_id': 'category',
    'category_name': 'Repair',
    'service_name': 'Lamp repair ${i + 1}',
    'base_price': 50,
    'pricing_type': 'Fixed',
    'estimated_duration': 30,
    'business_name': 'Workshop North',
    'overall_rating': 4.0,
    'total_reviews': 4,
  };
  @override
  Future<Map<String, dynamic>?> getProviderDetails(String id) async => {
    'business_name': 'Workshop North',
    'services': [service(0)],
    'cooldown_status': {
      'server_now': '2040-01-01T09:00:00Z',
      'cooldowns': [
        if (cancelled)
          {'service_id': 'service0', 'retry_at': '2040-01-01T09:30:00Z'},
      ],
    },
  };
  @override
  Future<List<ServiceItem>> searchServices({
    String? categoryId,
    String? categoryName,
    String? keyword,
    String? city,
    double? maxPrice,
    double? minRating,
    int limit = 21,
    int offset = 0,
  }) async => List.generate(40, (i) => ServiceItem.fromJson(service(i)))
      .where(
        (v) => v.name.toLowerCase().contains((keyword ?? '').toLowerCase()),
      )
      .skip(offset)
      .take(limit)
      .toList();
}

void main() {
  final db = Catalogue(), reviews = <Map<String, dynamic>>[];
  final rs = CustomerReviewService(
    rpc: (name, p) async {
      if (name == 'customer_review_queue') return [];
      if (name == 'customer_my_reviews') return List.of(reviews);
      if (name == 'customer_submit_review') {
        reviews.add({
          'provider_name': 'Workshop North',
          'service_name': 'Lamp repair',
          'review_comment': p['p_comment'],
          'rating_score': p['p_rating'],
        });
        return null;
      }
      throw StateError(name);
    },
  );
  final booking = CustomerTransactionService(
    rpc: (name, p) async {
      if (name != 'customer_cancel_booking') throw StateError(name);
      db.cancelled = true;
      return {'booking_id': 'booking', 'booking_status': 'Cancelled'};
    },
  );
  runApp(
    MaterialApp(
      theme: CustomerTheme.lightTheme,
      home: Builder(
        builder: (context) => Scaffold(
          body: SafeArea(
            child: ListView(
              children: [
                for (final name in [
                  'Review history',
                  'Booking restriction',
                  'Service catalogue',
                ])
                  ListTile(
                    title: Text(name),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (ctx) => Scaffold(
                          body: name == 'Review history'
                              ? CustomerMyReviewsScreen(service: rs)
                              : name == 'Booking restriction'
                              ? CustomerProviderDetailScreen(
                                  providerId: 'provider',
                                  heroTag: 'provider',
                                  browsingService: db,
                                )
                              : CustomerServiceListScreen(
                                  initialKeyword: 'Lamp',
                                  browsingService: db,
                                ),
                          floatingActionButton: name == 'Service catalogue'
                              ? null
                              : FloatingActionButton(
                                  tooltip: name == 'Review history'
                                      ? 'Submit fixture review'
                                      : 'Cancel fixture booking',
                                  child: const Icon(Icons.check),
                                  onPressed: () async {
                                    if (name == 'Review history') {
                                      await rs.submitReview(
                                        bookingId: 'booking',
                                        ratingScore: 4,
                                        comment: 'Lamp repair completed.',
                                      );
                                    } else {
                                      await booking.cancelBooking(
                                        'booking',
                                        'Change of plans',
                                      );
                                    }
                                  },
                                ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
