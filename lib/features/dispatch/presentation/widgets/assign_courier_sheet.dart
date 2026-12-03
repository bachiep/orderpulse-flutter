import 'package:flutter/material.dart';
import 'package:orderpulse_flutter/core/theme/app_theme.dart';
import 'package:orderpulse_flutter/features/dispatch/domain/courier_preset.dart';
import 'package:orderpulse_flutter/features/orders/domain/order.dart';

/// Interactive modal sheet for 1-tap nearby O2O courier assignment or custom rider entry.
class AssignCourierSheet extends StatefulWidget {
  const AssignCourierSheet({
    super.key,
    required this.order,
    this.presets = nearbyO2OCourierPresets,
    this.onSubmitted,
  });

  final Order order;
  final List<CourierPreset> presets;
  final ValueChanged<CourierAssignmentInput>? onSubmitted;

  static const int minEtaMinutes = 3;
  static const int maxEtaMinutes = 25;

  static Future<CourierAssignmentInput?> show(
    BuildContext context, {
    required Order order,
    List<CourierPreset> presets = nearbyO2OCourierPresets,
  }) {
    return showModalBottomSheet<CourierAssignmentInput>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => AssignCourierSheet(
        order: order,
        presets: presets,
      ),
    );
  }

  @override
  State<AssignCourierSheet> createState() => _AssignCourierSheetState();
}

class _AssignCourierSheetState extends State<AssignCourierSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _phoneController;
  late final TextEditingController _plateController;
  late final TextEditingController _vehicleController;
  late int _etaMinutes;
  String? _selectedPresetId;

  @override
  void initState() {
    super.initState();
    final order = widget.order;
    final hasExistingRider =
        order.riderName != null && order.riderName!.trim().isNotEmpty;

    if (hasExistingRider) {
      _nameController = TextEditingController(text: order.riderName ?? '');
      _phoneController =
          TextEditingController(text: order.riderPhone ?? '0903 418 812');
      _plateController =
          TextEditingController(text: order.riderPlate ?? '59-C1 731.04');
      _vehicleController =
          TextEditingController(text: order.riderVehicle ?? 'Honda Wave RSX');
      _etaMinutes = (order.riderEtaMinutes ?? 5).clamp(
        AssignCourierSheet.minEtaMinutes,
        AssignCourierSheet.maxEtaMinutes,
      );
      _selectedPresetId = _findMatchingPresetId(
        name: _nameController.text,
        plate: _plateController.text,
      );
    } else if (widget.presets.isNotEmpty) {
      final first = widget.presets.first;
      _nameController = TextEditingController(text: first.name);
      _phoneController = TextEditingController(text: first.phone);
      _plateController = TextEditingController(text: first.plate);
      _vehicleController = TextEditingController(text: first.vehicle);
      _etaMinutes = first.defaultEtaMinutes.clamp(
        AssignCourierSheet.minEtaMinutes,
        AssignCourierSheet.maxEtaMinutes,
      );
      _selectedPresetId = first.id;
    } else {
      _nameController = TextEditingController();
      _phoneController = TextEditingController();
      _plateController = TextEditingController();
      _vehicleController = TextEditingController();
      _etaMinutes = 5;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _plateController.dispose();
    _vehicleController.dispose();
    super.dispose();
  }

  String? _findMatchingPresetId({
    required String name,
    required String plate,
  }) {
    final normalizedName = name.trim().toLowerCase();
    final normalizedPlate = plate.trim().toLowerCase();
    for (final preset in widget.presets) {
      if (preset.name.toLowerCase() == normalizedName &&
          preset.plate.toLowerCase() == normalizedPlate) {
        return preset.id;
      }
    }
    return null;
  }

  void _selectPreset(CourierPreset preset) {
    setState(() {
      _selectedPresetId = preset.id;
      _nameController.text = preset.name;
      _phoneController.text = preset.phone;
      _plateController.text = preset.plate;
      _vehicleController.text = preset.vehicle;
      _etaMinutes = preset.defaultEtaMinutes.clamp(
        AssignCourierSheet.minEtaMinutes,
        AssignCourierSheet.maxEtaMinutes,
      );
    });
    _formKey.currentState?.validate();
  }

  void _onCustomFieldEdited() {
    final matched = _findMatchingPresetId(
      name: _nameController.text,
      plate: _plateController.text,
    );
    if (matched != _selectedPresetId) {
      setState(() => _selectedPresetId = matched);
    }
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final input = CourierAssignmentInput(
      riderName: _nameController.text.trim(),
      riderPhone: _phoneController.text.trim(),
      riderPlate: _plateController.text.trim(),
      riderVehicle: _vehicleController.text.trim(),
      etaMinutes: _etaMinutes,
    );
    widget.onSubmitted?.call(input);
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop(input);
    }
  }

  String? _requireNonEmpty(String? value, String label) {
    if (value == null || value.trim().isEmpty) {
      return '$label is required';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final kds = KdsColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.88;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, bottomInset + 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  Icons.two_wheeler_rounded,
                  size: 20,
                  color: kds.brandAccent,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Assign Delivery Courier',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: kds.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: kds.cardElevated,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: kds.border),
                  ),
                  child: Text(
                    widget.order.resolvedPickupCode,
                    style: tabularStyle(
                      textTheme.labelSmall?.copyWith(
                        color: kds.textPrimary,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Flexible(
              child: SingleChildScrollView(
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Nearby O2O Couriers',
                        style: textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: kds.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ...widget.presets.map((preset) {
                        final isSelected = _selectedPresetId == preset.id;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: InkWell(
                            key: ValueKey('courier_preset_${preset.id}'),
                            borderRadius: BorderRadius.circular(10),
                            onTap: () => _selectPreset(preset),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? kds.statusReadyContainer
                                    : kds.cardElevated,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: isSelected
                                      ? kds.statusReady
                                      : kds.border,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    isSelected
                                        ? Icons.radio_button_checked_rounded
                                        : Icons.radio_button_off_rounded,
                                    size: 18,
                                    color: isSelected
                                        ? kds.statusReady
                                        : kds.textSecondary,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          preset.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: textTheme.bodyMedium?.copyWith(
                                            fontWeight: FontWeight.w700,
                                            color: isSelected
                                                ? kds.onStatusReadyContainer
                                                : kds.textPrimary,
                                          ),
                                        ),
                                        Text(
                                          '${preset.vehicle} • ${preset.plate}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: tabularStyle(
                                            textTheme.labelSmall?.copyWith(
                                              color: isSelected
                                                  ? kds.onStatusReadyContainer
                                                  : kds.textSecondary,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        'ETA ${preset.defaultEtaMinutes}m',
                                        style: tabularStyle(
                                          textTheme.labelMedium?.copyWith(
                                            fontWeight: FontWeight.w800,
                                            color: isSelected
                                                ? kds.onStatusReadyContainer
                                                : kds.brandAccent,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        preset.distanceLabel,
                                        style: tabularStyle(
                                          textTheme.labelSmall?.copyWith(
                                            color: isSelected
                                                ? kds.onStatusReadyContainer
                                                : kds.textSecondary,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Estimated Pickup ETA (3–25m)',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.labelLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: kds.textPrimary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: kds.statusPreparingContainer,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color:
                                    kds.statusPreparing.withValues(alpha: 0.65),
                              ),
                            ),
                            child: Text(
                              'ETA ${_etaMinutes}m',
                              style: tabularStyle(
                                textTheme.labelSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: kds.onStatusPreparingContainer,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      Row(
                        children: [
                          IconButton(
                            tooltip: 'Decrease ETA',
                            constraints: const BoxConstraints(
                              minWidth: 36,
                              minHeight: 36,
                            ),
                            padding: EdgeInsets.zero,
                            onPressed:
                                _etaMinutes > AssignCourierSheet.minEtaMinutes
                                    ? () => setState(() => _etaMinutes -= 1)
                                    : null,
                            icon: const Icon(Icons.remove_circle_outline, size: 20),
                          ),
                          Expanded(
                            child: Slider(
                              min: AssignCourierSheet.minEtaMinutes.toDouble(),
                              max: AssignCourierSheet.maxEtaMinutes.toDouble(),
                              divisions: AssignCourierSheet.maxEtaMinutes -
                                  AssignCourierSheet.minEtaMinutes,
                              value: _etaMinutes.toDouble(),
                              label: '${_etaMinutes}m',
                              onChanged: (value) {
                                setState(() => _etaMinutes = value.round());
                              },
                            ),
                          ),
                          IconButton(
                            tooltip: 'Increase ETA',
                            constraints: const BoxConstraints(
                              minWidth: 36,
                              minHeight: 36,
                            ),
                            padding: EdgeInsets.zero,
                            onPressed:
                                _etaMinutes < AssignCourierSheet.maxEtaMinutes
                                    ? () => setState(() => _etaMinutes += 1)
                                    : null,
                            icon: const Icon(Icons.add_circle_outline, size: 20),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Courier Details',
                        style: textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: kds.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        key: const ValueKey('courier_name_field'),
                        controller: _nameController,
                        onChanged: (_) => _onCustomFieldEdited(),
                        decoration: const InputDecoration(
                          labelText: 'Courier Name',
                          isDense: true,
                        ),
                        validator: (v) => _requireNonEmpty(v, 'Courier name'),
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        key: const ValueKey('courier_phone_field'),
                        controller: _phoneController,
                        keyboardType: TextInputType.phone,
                        onChanged: (_) => _onCustomFieldEdited(),
                        decoration: const InputDecoration(
                          labelText: 'Phone Number',
                          isDense: true,
                        ),
                        validator: (v) => _requireNonEmpty(v, 'Phone number'),
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        key: const ValueKey('courier_plate_field'),
                        controller: _plateController,
                        onChanged: (_) => _onCustomFieldEdited(),
                        decoration: const InputDecoration(
                          labelText: 'License Plate',
                          isDense: true,
                        ),
                        validator: (v) => _requireNonEmpty(v, 'License plate'),
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        key: const ValueKey('courier_vehicle_field'),
                        controller: _vehicleController,
                        onChanged: (_) => _onCustomFieldEdited(),
                        decoration: const InputDecoration(
                          labelText: 'Vehicle Model',
                          isDense: true,
                        ),
                        validator: (v) => _requireNonEmpty(v, 'Vehicle model'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 42),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    onPressed: () {
                      if (Navigator.of(context).canPop()) {
                        Navigator.of(context).pop();
                      }
                    },
                    child: const Text(
                      'Cancel',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    key: const ValueKey('confirm_courier_button'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 42),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    onPressed: _submit,
                    icon: const Icon(Icons.check_rounded, size: 18),
                    label: const Text(
                      'Confirm Courier',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
