import 'package:equatable/equatable.dart';

/// Pre-seeded nearby O2O delivery courier candidate for 1-tap dispatch assignment.
class CourierPreset extends Equatable {
  const CourierPreset({
    required this.id,
    required this.name,
    required this.phone,
    required this.plate,
    required this.vehicle,
    required this.defaultEtaMinutes,
    required this.distanceLabel,
  });

  final String id;
  final String name;
  final String phone;
  final String plate;
  final String vehicle;
  final int defaultEtaMinutes;
  final String distanceLabel;

  @override
  List<Object?> get props => [
        id,
        name,
        phone,
        plate,
        vehicle,
        defaultEtaMinutes,
        distanceLabel,
      ];
}

/// Validated courier payload returned by [AssignCourierSheet].
class CourierAssignmentInput extends Equatable {
  const CourierAssignmentInput({
    required this.riderName,
    required this.riderPhone,
    required this.riderPlate,
    required this.riderVehicle,
    required this.etaMinutes,
  });

  final String riderName;
  final String riderPhone;
  final String riderPlate;
  final String riderVehicle;
  final int etaMinutes;

  @override
  List<Object?> get props => [
        riderName,
        riderPhone,
        riderPlate,
        riderVehicle,
        etaMinutes,
      ];
}

/// Nearby pre-seeded O2O couriers available around District 1 Kitchen.
const List<CourierPreset> nearbyO2OCourierPresets = [
  CourierPreset(
    id: 'courier-01',
    name: 'Nguyen Van Hung',
    phone: '0903 418 812',
    plate: '59-C1 731.04',
    vehicle: 'Honda Wave RSX',
    defaultEtaMinutes: 4,
    distanceLabel: '0.4 km away',
  ),
  CourierPreset(
    id: 'courier-02',
    name: 'Tran Duc Long',
    phone: '0908 615 294',
    plate: '59-X3 204.88',
    vehicle: 'Yamaha Exciter',
    defaultEtaMinutes: 6,
    distanceLabel: '0.8 km away',
  ),
  CourierPreset(
    id: 'courier-03',
    name: 'Le Minh Tri',
    phone: '0933 209 741',
    plate: '59-T2 991.50',
    vehicle: 'Honda Vision',
    defaultEtaMinutes: 9,
    distanceLabel: '1.2 km away',
  ),
];
