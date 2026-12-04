import '../../widgets/customer_selection_sheet.dart';
import '../../models/customer_explore_preferences.dart';
import '../../agent/agent_surface.dart';
import 'package:fyp2/Customer/widgets/customer_scaffold.dart';
import 'package:fyp2/shared/localization/app_language.dart';
import '../../widgets/customer_unread_badge.dart';
import '../../widgets/customer_refresh.dart';
import '../../widgets/customer_nav_insets.dart';
import '../../widgets/customer_dialogs.dart';
import 'package:flutter/material.dart';
import '../../core/customer_theme.dart';
import '../../services/customer_home_service.dart';
import '../../services/customer_address_service.dart';
import '../../services/customer_browsing_service.dart';
import 'add_address_map_screen.dart';
import '../browsing/customer_service_list_screen.dart';
import '../browsing/customer_provider_detail_screen.dart';

class CustomerHomeScreen extends StatefulWidget {
  final CustomerHomeService? homeService;
  final CustomerAddressService? addressService;
  final CustomerBrowsingService? browsingService;
  const CustomerHomeScreen({
    super.key,
    this.homeService,
    this.addressService,
    this.browsingService,
  });

  @override
  State<CustomerHomeScreen> createState() => _CustomerHomeScreenState();
}

class _CustomerHomeScreenState extends State<CustomerHomeScreen> {
  late final CustomerHomeService _homeService;
  late final CustomerAddressService _addressService;
  final _search = TextEditingController();
  String _address = 'Choose a service address';
  String _name = 'Customer';
  List<Map<String, dynamic>> _addresses = [];
  List<Map<String, dynamic>> _categories = [];
  List<Map<String, dynamic>> _providers = [];
  List<String> _preferences = [];
  bool _showOtherCategories = false;
  bool _loading = true;
  String? _error;
  int _requestVersion = 0;

  @override
  void initState() {
    super.initState();
    _homeService = widget.homeService ?? CustomerHomeService();
    _addressService = widget.addressService ?? CustomerAddressService();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final request = ++_requestVersion;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await Future.wait([
        _homeService.getCustomerHeaderData(),
        _homeService.getCategories(),
        _homeService.getRecommendedProviders(),
        _addressService.getSavedAddresses(),
      ]);
      if (!mounted || request != _requestVersion) return;
      final header = result[0] as Map<String, dynamic>;
      setState(() {
        _name = header['name'] as String? ?? 'Customer';
        _preferences = List<String>.from(
          header['service_preferences'] ?? const [],
        );
        _address = header['address'] as String;
        _categories = result[1] as List<Map<String, dynamic>>;
        _providers = result[2] as List<Map<String, dynamic>>;
        _addresses = result[3] as List<Map<String, dynamic>>;
      });
    } catch (_) {
      if (!mounted || request != _requestVersion) return;
      setState(
        () => _error =
            'Unable to load your services. Check your connection and retry.',
      );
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

  void _browse({String? category, String? categoryId}) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CustomerServiceListScreen(
          initialCategory: category,
          initialCategoryId: categoryId,
          initialKeyword: category == null ? _search.text.trim() : null,
          browsingService: widget.browsingService,
        ),
      ),
    );
  }

  Future<void> _pickAddress() async {
    final selected = await showCustomerSelection<String>(
      context: context,
      title: tr('Service Address'),
      selected: _addresses
          .where((address) => address['is_default'] == true)
          .map((address) => address['address_id'] as String)
          .firstOrNull,
      emptyMessage: tr('Add an address to use when making a booking.'),
      choices: [
        for (final address in _addresses)
          CustomerChoice(
            value: address['address_id'] as String,
            label: tr(address['label'] as String? ?? 'Address'),
            subtitle:
                [
                      address['address_line'],
                      address['city'],
                      address['state'],
                      address['postcode'],
                    ]
                    .where(
                      (part) =>
                          part != null && part.toString().trim().isNotEmpty,
                    )
                    .join(', '),
            icon: Icons.location_on_outlined,
          ),
      ],
      footerBuilder: (sheetContext) => OutlinedButton(
        style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
        onPressed: () => Navigator.pop(sheetContext, 'add'),
        child: Text(tr('Add service address')),
      ),
    );
    if (!mounted || selected == null) return;
    if (selected == 'add') {
      final address = await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const AddAddressMapScreen()),
      );
      if (mounted && address != null) await _load();
      return;
    }
    try {
      await _addressService.setDefaultAddress(selected, '');
      if (mounted) await _load();
    } catch (_) {
      if (mounted) {
        CustomerDialogs.show(
          context,
          message: tr('Unable to change your address. Please retry.'),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    AppLanguage.watch(context);
    final preferred = CustomerExplorePreferences.categories(
      _categories,
      _preferences,
    );
    final all = CustomerExplorePreferences.categories(
      _categories,
      _preferences,
      includeOthers: true,
    );
    final categories = _showOtherCategories ? all : preferred;
    return CustomerScaffold(
      agentScreen: 'explore',
      agentReady: !_loading,
      backgroundColor: CustomerTheme.background,
      body: CustomerRefresh(
        onRefresh: _load,
        child: CustomScrollView(
          primary: true,
          physics: customerScrollPhysics(context),
          slivers: [
            SliverToBoxAdapter(child: _header()),
            if (_loading)
              const SliverToBoxAdapter(child: LinearProgressIndicator()),
            if (_error != null)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      Text(tr(_error!), textAlign: TextAlign.center),
                      TextButton(onPressed: _load, child: Text(tr('Retry'))),
                    ],
                  ),
                ),
              ),
            if (!_loading && _error == null) ...[
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              tr('Service Categories'),
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: () {
                              _search.clear();
                              _browse();
                            },
                            child: Text(tr('View all')),
                          ).agent('All services'),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (_categories.isEmpty)
                        Text(tr('No service categories are available yet.')),
                    ],
                  ),
                ),
              ),
              if (preferred.length < all.length)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        AnimatedSize(
                          duration:
                              MediaQuery.disableAnimationsOf(context) ||
                                  MediaQuery.accessibleNavigationOf(context)
                              ? Duration.zero
                              : const Duration(milliseconds: 320),
                          curve: Curves.easeInOutCubic,
                          alignment: Alignment.topCenter,
                          child: LayoutBuilder(
                            builder: (_, constraints) {
                              final columns = constraints.maxWidth >= 500
                                  ? 4
                                  : 3;
                              final width =
                                  (constraints.maxWidth - (columns - 1) * 8) /
                                  columns;
                              return Wrap(
                                spacing: 8,
                                runSpacing: 12,
                                children: categories
                                    .map(
                                      (category) => SizedBox(
                                        width: width,
                                        height:
                                            80 +
                                            40 *
                                                MediaQuery.textScalerOf(
                                                  context,
                                                ).scale(1),
                                        child: _categoryCard(category),
                                      ),
                                    )
                                    .toList(),
                              );
                            },
                          ),
                        ),

                        TextButton(
                          key: const ValueKey('explore-other-categories'),
                          onPressed: () => setState(
                            () => _showOtherCategories = !_showOtherCategories,
                          ),
                          child: Text(
                            _showOtherCategories
                                ? tr('Show preferred services')
                                : tr('Show other services'),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  sliver: SliverLayoutBuilder(
                    builder: (context, constraints) {
                      return SliverGrid.builder(
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: constraints.crossAxisExtent >= 500
                              ? 4
                              : 3,
                          mainAxisSpacing: 12,
                          crossAxisSpacing: 8,
                          mainAxisExtent:
                              80 +
                              40 * MediaQuery.textScalerOf(context).scale(1),
                        ),
                        itemCount: categories.length,
                        itemBuilder: (_, index) =>
                            _categoryCard(categories[index]),
                      );
                    },
                  ),
                ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 28),
                      Text(
                        tr('Verified Providers'),
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),

                      const SizedBox(height: 12),
                      if (_providers.isEmpty)
                        Text(
                          tr(
                            _preferences.isEmpty
                                ? 'No verified providers with available services yet.'
                                : 'No verified providers match your preferences yet. Browse all services to explore more.',
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: SliverList.builder(
                  itemCount: _providers.length,
                  itemBuilder: (_, index) => _providerCard(_providers[index]),
                ),
              ),
            ],
            SliverToBoxAdapter(
              child: SizedBox(height: 28 + CustomerNavInsets.bottomOf(context)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _categoryCard(Map<String, dynamic> category) => Card(
    margin: EdgeInsets.zero,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
      side: const BorderSide(color: Color(0xFFE9E3DE)),
    ),
    child: InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => _browse(category: category['category_name'] as String),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 14),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              categoryIconForKey(category['icon_url']),
              color: CustomerTheme.primary,
              size: 32,
            ),
            const SizedBox(height: 8),
            Expanded(
              child: Center(
                child: Text(
                  tr(category['category_name'] as String),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ],
        ),
      ),
    ).agent(category['category_name'] as String),
  );

  Widget _header() => Container(
    padding: EdgeInsets.fromLTRB(
      20,
      20 + MediaQuery.paddingOf(context).top,
      20,
      24,
    ),
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        colors: [CustomerTheme.primaryDark, CustomerTheme.primary],
      ),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(tr('Good day,'), style: TextStyle(color: Colors.white)),
                  Text(
                    _name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
            CustomerChatButton(
              color: Colors.white,
              enabled: widget.homeService == null,
            ),
          ],
        ),
        const SizedBox(height: 12),
        InkWell(
          onTap: _loading ? null : _pickAddress,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              children: [
                const Icon(
                  Icons.location_on_outlined,
                  color: Colors.white,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    tr(_address),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white),
                  ),
                ),
                const Icon(Icons.expand_more, color: Colors.white),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _search,
          maxLength: 120,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => _browse(),
          decoration: InputDecoration(
            counterText: '',
            hintText: trOrNull('What service do you need?'),
            prefixIcon: const Icon(Icons.search, color: CustomerTheme.primary),
            suffixIcon: IconButton(
              tooltip: trOrNull('Search services'),
              onPressed: () => _browse(),
              icon: const Icon(Icons.arrow_forward),
            ).agent('Search services'),
          ),
        ).agent(
          'Service search',
          capability: AgentCapability.input,
          controller: _search,
        ),
      ],
    ),
  );

  Widget _reason(String label) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: CustomerTheme.primarySurface,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(label, style: Theme.of(context).textTheme.bodySmall),
  );

  Widget _providerCard(Map<String, dynamic> provider) {
    final count = (provider['total_reviews'] as num?)?.toInt() ?? 0;
    final rating = (provider['overall_rating'] as num?)?.toDouble() ?? 0;
    final price = (provider['base_price'] as num).toDouble();
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => CustomerProviderDetailScreen(
              providerId: provider['provider_id'] as String,
              heroTag: 'home-provider-${provider['provider_id']}',
              browsingService: widget.browsingService,
            ),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ProviderAvatar(
                photoUrl: provider['image_url'] as String?,
                size: 48,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      provider['business_name'] as String,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 17,
                      ),
                    ),
                    Text(
                      provider['service_name'] as String,
                      style: const TextStyle(
                        color: CustomerTheme.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      tr(
                        count == 0
                            ? 'No reviews yet'
                            : tr("{0} ★ · {1} reviews", [
                                rating.toStringAsFixed(1),
                                count,
                              ]),
                      ),
                    ),
                    if (provider['has_slots'] == true ||
                        provider['distance_km'] is num)
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          if (provider['has_slots'] == true)
                            _reason(tr('Appointments within 7 days')),
                          if (provider['in_coverage'] == true)
                            _reason(tr('Within service radius')),
                          if (provider['in_coverage'] == false)
                            _reason(tr('Outside service radius')),
                          if (provider['distance_km'] case final num distance)
                            _reason(
                              tr('{0} km from default address', [
                                distance.toStringAsFixed(1),
                              ]),
                            ),
                        ],
                      ),
                    Text(
                      tr("From RM {0}{1}", [
                        price.toStringAsFixed(2),
                        provider['pricing_type'] == 'Hourly' ? tr('/hour') : '',
                      ]),
                      style: const TextStyle(
                        color: CustomerTheme.primaryDark,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      tr('View services & book'),
                      style: TextStyle(color: CustomerTheme.primaryDark),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right,
                color: CustomerTheme.textSecondary,
              ),
            ],
          ),
        ),
      ).agent(provider['business_name'] as String),
    );
  }
}

// Supabase stores the Material icon selected in the category editor.
IconData categoryIconForKey(Object? key) =>
    const <String, IconData>{
      'Icons.plumbing': Icons.plumbing,
      // The admin water-heater preset uses the heat-pump glyph in Flutter.
      'Icons.water_heater': Icons.heat_pump,
      'Icons.electrical_services': Icons.electrical_services,
      'Icons.lightbulb_outline': Icons.lightbulb_outline,
      'Icons.smart_toy_outlined': Icons.smart_toy_outlined,
      'Icons.ac_unit': Icons.ac_unit,
      'Icons.cleaning_services': Icons.cleaning_services,
      'Icons.window_outlined': Icons.window_outlined,
      'Icons.handyman': Icons.handyman,
      'Icons.home_repair_service': Icons.home_repair_service,
      'Icons.format_paint': Icons.format_paint,
      'Icons.foundation': Icons.foundation,
      'Icons.carpenter': Icons.carpenter,
      'Icons.pest_control': Icons.pest_control,
      'Icons.grass': Icons.grass,
      'Icons.local_shipping': Icons.local_shipping,
      'Icons.inventory_2_outlined': Icons.inventory_2_outlined,
      'Icons.kitchen': Icons.kitchen,
      'Icons.roofing': Icons.roofing,
      'Icons.water_damage': Icons.water_damage,
      'Icons.security': Icons.security,
      'Icons.lock_outline': Icons.lock_outline,
      'Icons.local_laundry_service': Icons.local_laundry_service,
      'Icons.pets': Icons.pets,
      'Icons.directions_car': Icons.directions_car,
      'Icons.computer': Icons.computer,
      'Icons.chat_bubble_outline': Icons.chat_bubble_outline,
      'Icons.build': Icons.build,
      'Icons.build_outlined': Icons.build_outlined,
      'Icons.bolt': Icons.bolt,
      'Icons.water_drop_outlined': Icons.water_drop_outlined,
    }[key] ??
    Icons.home_repair_service_outlined;
