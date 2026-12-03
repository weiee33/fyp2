import '../../widgets/service_cooldown.dart';
import '../../agent/agent_surface.dart';
import 'package:fyp2/Customer/widgets/customer_scaffold.dart';
import 'package:fyp2/shared/localization/app_language.dart';
import '../../widgets/customer_refresh.dart';
import '../../widgets/customer_dialogs.dart';
import '../../../shared/chat/chat_screen.dart';
import 'package:flutter/material.dart';
import '../../core/customer_theme.dart';
import '../../services/customer_browsing_service.dart';
import '../booking/customer_booking_form_screen.dart';

class CustomerProviderDetailScreen extends StatefulWidget {
  final String providerId;
  final String heroTag;
  final String? selectedServiceId;
  final CustomerBrowsingService? browsingService;

  const CustomerProviderDetailScreen({
    super.key,
    required this.providerId,
    required this.heroTag,
    this.selectedServiceId,
    this.browsingService,
  });

  @override
  State<CustomerProviderDetailScreen> createState() =>
      _CustomerProviderDetailScreenState();
}

class _CustomerProviderDetailScreenState
    extends State<CustomerProviderDetailScreen>
    with WidgetsBindingObserver {
  late final CustomerBrowsingService _service;
  Map<String, dynamic>? _provider;
  bool _loading = true;
  String? _error;
  int _requestVersion = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _service = widget.browsingService ?? CustomerBrowsingService();
    _fetch();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _fetch();
  }

  Future<void> _fetch() async {
    final request = ++_requestVersion;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await _service.getProviderDetails(widget.providerId);
      if (!mounted || request != _requestVersion) return;
      setState(() => _provider = result);
    } catch (_) {
      if (!mounted || request != _requestVersion) return;
      setState(() => _error = 'Unable to load this provider. Please retry.');
      CustomerDialogs.show(
        context,
        title: tr('Unable to load'),
        message: _error!,
      );
    } finally {
      if (mounted && request == _requestVersion) {
        setState(() => _loading = false);
      }
    }
  }

  List<Map<String, dynamic>> _rows(String field) =>
      ((_provider?[field] as List?) ?? [])
          .map((r) => Map<String, dynamic>.from(r as Map))
          .toList();

  @override
  Widget build(BuildContext context) {
    AppLanguage.watch(context);
    final provider = _provider;
    final services = _rows('services');
    // Preserve the service selected in search rather than silently changing it.
    final selected = services.indexWhere(
      (s) => s['service_id'] == widget.selectedServiceId,
    );
    if (selected > 0) services.insert(0, services.removeAt(selected));
    final certifications = _rows('certifications');
    final reviews = _rows('reviews');
    final rating = (provider?['overall_rating'] as num?)?.toDouble() ?? 0;
    final reviewCount = (provider?['total_reviews'] as num?)?.toInt() ?? 0;
    return CustomerScaffold(
      agentScreen: 'provider',
      agentReady: !_loading,
      backgroundColor: CustomerTheme.background,
      appBar: AppBar(
        leading: BackButton().agent('Back'),
        title: Text(tr('Provider Details')),
        actions: [
          IconButton(
            tooltip: trOrNull('Chat with provider'),
            onPressed: _provider == null
                ? null
                : () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) =>
                          ConversationScreen(providerId: widget.providerId),
                    ),
                  ),
            icon: const Icon(Icons.chat_bubble_outline),
          ),
        ],
      ),
      body: CustomerRefresh(
        onRefresh: _fetch,
        child: ListView(
          primary: true,
          physics: customerScrollPhysics(context),
          padding: const EdgeInsets.all(20),
          children: [
            if (_loading) const LinearProgressIndicator(),
            if (_error != null) ...[
              Padding(
                padding: const EdgeInsets.all(24),
                child: Text(tr(_error!), textAlign: TextAlign.center),
              ),
              TextButton(onPressed: _fetch, child: Text(tr('Retry'))),
            ] else if (provider == null && !_loading)
              Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Text(
                  tr(
                    'This provider is no longer available. Return to search to find another service.',
                  ),
                  textAlign: TextAlign.center,
                ),
              )
            else if (provider != null) ...[
              _ProfileSection(
                children: [
                  Row(
                    children: [
                      Hero(
                        tag: widget.heroTag,
                        child: ProviderAvatar(
                          photoUrl: provider['profile_photo_url'] as String?,
                          size: 64,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              provider['business_name'] as String,
                              style: Theme.of(context).textTheme.titleLarge
                                  ?.copyWith(fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 4),
                            _DetailFact(
                              Icons.verified,
                              tr('Verified provider'),
                              color: CustomerTheme.success,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 28),
                  Wrap(
                    spacing: 20,
                    runSpacing: 8,
                    children: [
                      _DetailFact(Icons.reviews_outlined, switch (reviewCount) {
                        0 => tr('No reviews yet'),
                        1 => tr('{0} ★ · 1 review', [
                          rating.toStringAsFixed(1),
                        ]),
                        _ => tr('{0} ★ · {1} reviews', [
                          rating.toStringAsFixed(1),
                          reviewCount,
                        ]),
                      }),
                      if ((provider['city'] as String?)?.trim().isNotEmpty ==
                          true)
                        _DetailFact(
                          Icons.place_outlined,
                          provider['city'] as String,
                        ),
                    ],
                  ),
                ],
              ),
              if (selected >= 0) _serviceCard(services.first, provider),
              const SizedBox(height: 16),
              _ProfileSection(
                children: [
                  const _Heading('About'),
                  Text(
                    (provider['bio'] as String?)?.trim().isNotEmpty == true
                        ? (provider['bio'] as String).trim()
                        : tr('No description provided.'),
                    textAlign: TextAlign.justify,
                    style: Theme.of(
                      context,
                    ).textTheme.bodyMedium?.copyWith(height: 1.5),
                  ),
                  if (provider['years_experience'] != null ||
                      provider['service_radius_km'] != null) ...[
                    const Divider(height: 28),
                    Wrap(
                      spacing: 20,
                      runSpacing: 8,
                      children: [
                        if (provider['years_experience'] != null)
                          _DetailFact(
                            Icons.work_outline,
                            tr('{0} years of experience', [
                              provider['years_experience'],
                            ]),
                          ),
                        if (provider['service_radius_km'] != null)
                          _DetailFact(
                            Icons.radar,
                            tr('Service radius: {0} km', [
                              provider['service_radius_km'],
                            ]),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
              if (certifications.isNotEmpty) ...[
                const SizedBox(height: 16),
                _ProfileSection(
                  children: [
                    const _Heading('Verified credentials'),
                    for (var i = 0; i < certifications.length; i++) ...[
                      if (i > 0) const Divider(height: 20),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        minVerticalPadding: 0,
                        leading: const Icon(
                          Icons.workspace_premium_outlined,
                          color: CustomerTheme.success,
                        ),
                        title: Text(
                          certifications[i]['certification_name'] as String,
                        ),
                        subtitle: certifications[i]['issuer'] == null
                            ? null
                            : Text(certifications[i]['issuer'].toString()),
                      ),
                    ],
                  ],
                ),
              ],
              const SizedBox(height: 24),
              if (selected < 0 || services.length > 1)
                const _Heading('Available services'),
              if (services.isEmpty)
                Text(tr('No bookable services are currently available.')),
              if (widget.selectedServiceId != null && selected < 0)
                Padding(
                  padding: EdgeInsets.only(bottom: 12),
                  child: Text(
                    tr('The service you selected is no longer available.'),
                  ),
                ),
              ...services
                  .skip(selected >= 0 ? 1 : 0)
                  .map((s) => _serviceCard(s, provider)),
              const SizedBox(height: 24),
              const _Heading('Recent customer reviews'),
              if (reviews.isEmpty) Text(tr('No reviews yet.')),
              ...reviews.map(
                (review) => Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                review['customer_name'] as String? ??
                                    tr('Verified customer'),
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            Text(tr('${review['rating_score']} ★')),
                          ],
                        ),
                        if ((review['review_comment'] as String?)?.isNotEmpty ==
                            true) ...[
                          const SizedBox(height: 8),
                          Text(review['review_comment'] as String),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              if (reviewCount > reviews.length)
                Text(
                  tr("Showing the latest {0} of {1} reviews.", [
                    reviews.length,
                    reviewCount,
                  ]),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _serviceCard(
    Map<String, dynamic> service,
    Map<String, dynamic> provider,
  ) {
    final price = (service['base_price'] as num).toDouble();
    final hourly = service['pricing_type'] == 'Hourly';
    final status = provider['cooldown_status'] as Map?;
    final cooldowns = (status?['cooldowns'] as List?) ?? [];
    final match = cooldowns
        .where((c) => c['service_id'] == service['service_id'])
        .firstOrNull;
    return ServiceCooldown(
      key: ValueKey(service['service_id']),
      retryAt: DateTime.tryParse(match?['retry_at']?.toString() ?? ''),
      serverNow: DateTime.tryParse(status?['server_now']?.toString() ?? ''),
      builder: (context, countdown) => Card(
        margin: const EdgeInsets.only(bottom: 12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      service['service_name'] as String,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  if (countdown != null) ...[
                    const SizedBox(width: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: CustomerTheme.primarySurface,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        countdown,
                        style: const TextStyle(
                          color: CustomerTheme.primaryDark,
                          fontWeight: FontWeight.w600,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 8),
              Text(
                tr('RM ${price.toStringAsFixed(2)}${hourly ? '/hour' : ''}'),
                style: const TextStyle(
                  color: CustomerTheme.primaryDark,
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (service['estimated_duration'] != null)
                Text(tr("{0} minutes", [service['estimated_duration']])),
              if ((service['description'] as String?)?.isNotEmpty == true) ...[
                const SizedBox(height: 8),
                Text(service['description'] as String),
              ],
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: _loading || _error != null || countdown != null
                    ? null
                    : () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => CustomerBookingFormScreen(
                              serviceData: service,
                              providerData: provider,
                            ),
                          ),
                        );
                        if (mounted) await _fetch();
                      },
                child: Text(tr('Choose date & book')),
              ).agent(
                'Prepare booking: ${service['service_name']} · ${provider['business_name']}',
                enabled: !_loading && _error == null && countdown == null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProfileSection extends StatelessWidget {
  final List<Widget> children;
  const _ProfileSection({required this.children});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: CustomerTheme.cardColor,
      border: Border.all(color: CustomerTheme.borderColor),
      borderRadius: BorderRadius.circular(16),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );
}

class _DetailFact extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  const _DetailFact(
    this.icon,
    this.label, {
    this.color = CustomerTheme.primaryDark,
  });

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, color: color, size: 18),
      const SizedBox(width: 6),
      Flexible(
        child: Text(label, style: Theme.of(context).textTheme.bodyMedium),
      ),
    ],
  );
}

class _Heading extends StatelessWidget {
  final String text;
  const _Heading(this.text);
  @override
  Widget build(BuildContext context) {
    AppLanguage.watch(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(
        tr(text),
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
      ),
    );
  }
}

/// A failed/empty image is never allowed to break discovery navigation.
class ProviderAvatar extends StatelessWidget {
  final String? photoUrl;
  final double size;
  const ProviderAvatar({super.key, this.photoUrl, this.size = 48});
  @override
  Widget build(BuildContext context) {
    AppLanguage.watch(context);
    final fallback = ColoredBox(
      color: CustomerTheme.primarySurface,
      child: Icon(Icons.handyman, color: CustomerTheme.primary, size: size / 2),
    );
    return ClipOval(
      child: SizedBox.square(
        dimension: size,
        child: photoUrl?.isNotEmpty == true
            ? Image.network(
                photoUrl!,
                cacheWidth: (size * MediaQuery.devicePixelRatioOf(context))
                    .ceil(),
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => fallback,
              )
            : fallback,
      ),
    );
  }
}
