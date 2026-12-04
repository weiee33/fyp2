import '../../agent/agent_surface.dart';
import 'package:fyp2/Customer/widgets/customer_scaffold.dart';
import '../../widgets/customer_selection_sheet.dart';
import 'package:fyp2/shared/localization/app_language.dart';
import '../../widgets/booking_section.dart';
import '../../widgets/customer_dialogs.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/customer_theme.dart';
import '../../models/booking_model.dart';
import '../../services/customer_address_service.dart';
import '../../services/customer_transaction_service.dart';
import '../home/add_address_map_screen.dart';
import 'customer_booking_detail_screen.dart';

class CustomerBookingFormScreen extends StatefulWidget {
  final Map<String, dynamic> serviceData;
  final Map<String, dynamic> providerData;
  final CustomerTransactionService? transactions;
  final CustomerAddressService? addresses;
  const CustomerBookingFormScreen({
    super.key,
    required this.serviceData,
    required this.providerData,
    this.transactions,
    this.addresses,
  });
  @override
  State<CustomerBookingFormScreen> createState() =>
      _CustomerBookingFormScreenState();
}

class _CustomerBookingFormScreenState extends State<CustomerBookingFormScreen> {
  late final CustomerTransactionService _transactions =
      widget.transactions ?? CustomerTransactionService();
  late final CustomerAddressService _addressService =
      widget.addresses ?? CustomerAddressService();
  final _instructions = TextEditingController();
  DateTime _date = DateTime.now().toUtc().add(
    const Duration(hours: 8, days: 1),
  );
  List<BookingSlot> _slots = [];
  List<Map<String, dynamic>> _addresses = [];
  String? _addressId;
  String? _time;
  String? _slotsError;
  String? _addressError;
  bool _loadingSlots = true;
  bool _loadingAddresses = true;
  bool _saving = false;
  int _slotRequest = 0;
  String _requestId = CustomerTransactionService.newRequestId();
  @override
  void initState() {
    super.initState();
    _loadSlots();
    _loadAddresses();
  }

  @override
  void dispose() {
    _instructions.dispose();
    super.dispose();
  }

  Future<void> _loadSlots() async {
    final request = ++_slotRequest;
    setState(() {
      _loadingSlots = true;
      _slotsError = null;
      _time = null;
    });
    try {
      final slots = await _transactions.getAvailableTimeSlots(
        serviceId: widget.serviceData['service_id'] as String,
        date: _date,
      );
      if (mounted && request == _slotRequest) setState(() => _slots = slots);
    } catch (error) {
      if (mounted && request == _slotRequest) {
        setState(() => _slotsError = bookingError(error));
        CustomerDialogs.show(
          context,
          title: tr('Unable to load times'),
          message: bookingError(error),
        );
      }
    } finally {
      if (mounted && request == _slotRequest) {
        setState(() => _loadingSlots = false);
      }
    }
  }

  Future<void> _loadAddresses() async {
    setState(() {
      _loadingAddresses = true;
      _addressError = null;
    });
    try {
      final addresses = await _addressService.getSavedAddresses();
      if (!mounted) return;
      setState(() {
        _addresses = addresses;
        if (!addresses.any((row) => row['address_id'] == _addressId)) {
          _addressId = addresses.isEmpty
              ? null
              : addresses.first['address_id'] as String;
        }
      });
    } catch (error) {
      if (mounted) {
        setState(() => _addressError = bookingError(error));
        CustomerDialogs.show(
          context,
          title: tr('Unable to load addresses'),
          message: bookingError(error),
        );
      }
    } finally {
      if (mounted) setState(() => _loadingAddresses = false);
    }
  }

  Map<String, dynamic> get _selectedAddress => _addresses.firstWhere(
    (address) => address['address_id'] == _addressId,
    orElse: () => _addresses.first,
  );

  String _addressText(Map<String, dynamic> address) =>
      [
            address['address_line'],
            address['city'],
            address['state'],
            address['postcode'],
          ]
          .where((part) => part != null && part.toString().trim().isNotEmpty)
          .join(', ');

  Future<void> _chooseAddress() async {
    final value = await showCustomerSelection<String>(
      agentChoices: true,
      context: context,
      title: tr('Service Address'),
      selected: _addressId,
      choices: [
        for (final address in _addresses)
          CustomerChoice(
            value: address['address_id'] as String,
            label: tr(address['label'] as String? ?? 'Address'),
            subtitle: _addressText(address),
            icon: Icons.location_on_outlined,
          ),
      ],
    );
    if (value != null && mounted) {
      setState(() {
        _addressId = value;
        _requestId = CustomerTransactionService.newRequestId();
      });
    }
  }

  Future<void> _chooseDate() async {
    final malaysia = DateTime.now().toUtc().add(const Duration(hours: 8));
    final today = DateTime(malaysia.year, malaysia.month, malaysia.day);
    final date = await showDatePicker(
      builder: (context, child) => CustomerActionTheme(
        child: AgentSurface(
          name: 'date_picker',
          localChoices: true,
          child: child!,
        ),
      ),
      context: context,
      initialDate: _date,
      firstDate: today,
      lastDate: today.add(const Duration(days: 90)),
    );
    if (date == null || !mounted) return;
    setState(() {
      _date = date;
      _requestId = CustomerTransactionService.newRequestId();
    });
    await _loadSlots();
  }

  Future<void> _book() async {
    if (_saving || _time == null || _addressId == null) return;
    setState(() => _saving = true);
    try {
      final booking = await _transactions.createPendingBooking(
        serviceId: widget.serviceData['service_id'] as String,
        addressId: _addressId!,
        date: _date,
        scheduledTime: _time!,
        requestId: _requestId,
        specialInstructions: _instructions.text.trim(),
      );
      if (!mounted) return;
      await CustomerDialogs.show(
        context,
        title: tr('Success'),
        message: tr(
          'Your booking request was sent. Wait for the provider to accept before paying.',
        ),
      );
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => CustomerBookingDetailScreen(
            bookingId: booking.id,
            transactions: _transactions,
          ),
        ),
      );
    } catch (error) {
      if (mounted) CustomerDialogs.show(context, message: bookingError(error));
      // Keep the request token: a lost response must not create a second booking.
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    AppLanguage.watch(context);
    final price =
        double.tryParse(
          (widget.serviceData['quoted_amount'] ??
                  widget.serviceData['base_price'])
              .toString(),
        ) ??
        0;
    final canBook =
        !_saving &&
        !_loadingSlots &&
        !_loadingAddresses &&
        _time != null &&
        _addressId != null &&
        _slotsError == null &&
        _addressError == null;
    return CustomerScaffold(
      agentScreen: 'booking_form',
      bookingSelection: {
        'date': DateFormat('yyyy-MM-dd').format(_date),
        'time': _time,
        'address_label': _addressId == null || _addresses.isEmpty
            ? null
            : String.fromCharCodes(
                (_selectedAddress['label'] as String? ?? 'Address').runes
                    .where((c) => c >= 32)
                    .take(80),
              ),
      },
      agentReady: !_saving && !_loadingSlots && !_loadingAddresses,
      appBar: AppBar(
        leading: BackButton().agent('Back'),
        title: Text(tr('Book Service')),
      ),
      body: AbsorbPointer(
        absorbing: _saving,
        child: ListView(
          primary: true,
          physics: customerScrollPhysics(context),
          padding: const EdgeInsets.all(20),
          children: [
            BookingSection(
              title: tr('Your service'),
              highlighted: true,
              children: [
                Text(
                  widget.serviceData['service_name']?.toString() ??
                      tr('Service'),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                Text(widget.providerData['business_name']?.toString() ?? ''),
                const SizedBox(height: 12),
                Text(
                  tr('RM ${price.toStringAsFixed(2)}'),
                  style: const TextStyle(
                    fontSize: 22,
                    color: CustomerTheme.primary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  tr(
                    'The current price and appointment will be checked when you book.',
                  ),
                ),
              ],
            ),
            BookingSection(
              title: tr('1. Service address'),
              children: [
                if (_loadingAddresses)
                  const LinearProgressIndicator()
                else if (_addressError != null) ...[
                  Text(tr(_addressError!)),
                  TextButton(
                    onPressed: _loadAddresses,
                    child: Text(tr('Retry addresses')),
                  ),
                ] else if (_addresses.isEmpty)
                  Text(tr('Add a saved address before booking.'))
                else
                  Material(
                    color: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: const BorderSide(color: CustomerTheme.borderColor),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      key: const ValueKey('service-address-picker'),
                      onTap: _chooseAddress,
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.home_outlined,
                              color: CustomerTheme.primary,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    tr(
                                      _selectedAddress['label'] as String? ??
                                          'Address',
                                    ),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    _addressText(_selectedAddress),
                                    style: const TextStyle(
                                      color: CustomerTheme.textSecondary,
                                      height: 1.4,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            const Icon(
                              Icons.keyboard_arrow_down_rounded,
                              color: CustomerTheme.textSecondary,
                            ),
                          ],
                        ),
                      ),
                    ).agent('Choose service address'),
                  ),
                TextButton.icon(
                  onPressed: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const AddAddressMapScreen(),
                      ),
                    );
                    if (mounted) await _loadAddresses();
                  },
                  icon: const Icon(Icons.add_location_alt_outlined),
                  label: Text(tr('Add address')),
                ),
              ],
            ),
            BookingSection(
              title: tr('2. Appointment'),
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(tr('Appointment date')),
                  subtitle: Text(
                    tr("{0} · Malaysia time", [
                      DateFormat.yMMMEd().format(_date),
                    ]),
                  ),
                  trailing: const Icon(Icons.calendar_month),
                  onTap: _chooseDate,
                ).agent(
                  'Choose appointment date (selected: ${DateFormat('yyyy-MM-dd').format(_date)})',
                ),
                const SizedBox(height: 12),
                Text(
                  tr('Available times'),
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                if (_loadingSlots)
                  const LinearProgressIndicator()
                else if (_slotsError != null) ...[
                  Text(tr(_slotsError!)),
                  TextButton(
                    onPressed: _loadSlots,
                    child: Text(tr('Retry availability')),
                  ),
                ] else if (_slots.isEmpty)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(tr('No appointments available on this date.')),
                      TextButton.icon(
                        onPressed: _chooseDate,
                        icon: const Icon(Icons.event_available),
                        label: Text(tr('Choose another date')),
                      ),
                    ],
                  )
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _slots
                        .map(
                          (slot) =>
                              ChoiceChip(
                                label: Text(tr(slot.label)),
                                selected: _time == slot.time,
                                onSelected: (_) => setState(() {
                                  _time = slot.time;
                                  _requestId =
                                      CustomerTransactionService.newRequestId();
                                }),
                              ).agent(
                                '${slot.label}${_time == slot.time ? ' (selected)' : ''}',
                              ),
                        )
                        .toList(),
                  ),
              ],
            ),
            BookingSection(
              title: tr('3. Extra details'),
              children: [
                TextField(
                  controller: _instructions,
                  maxLines: 3,
                  maxLength: 1000,
                  decoration: InputDecoration(
                    labelText: trOrNull('Instructions (optional)'),
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (_) =>
                      _requestId = CustomerTransactionService.newRequestId(),
                ).agent(
                  'Booking instructions',
                  capability: AgentCapability.input,
                  controller: _instructions,
                  onInput: (_) =>
                      _requestId = CustomerTransactionService.newRequestId(),
                  maxLength: 500,
                ),
              ],
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child:
              FilledButton(
                onPressed: canBook ? _book : null,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: _saving
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(tr('Create booking')),
                ),
              ).agent(
                'Create booking — customer confirmation required',
                enabled: canBook,
                capability: AgentCapability.handoff,
              ),
        ),
      ),
    );
  }
}
