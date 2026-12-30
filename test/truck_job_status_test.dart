import 'package:car_insurance_app/features/accidents/domain/accident.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('delivery moves a tow job into past jobs', () {
    for (final status in [AccidentStatus.accepted, AccidentStatus.truckOnWay]) {
      expect(status.isTruckActive, isTrue);
    }
    for (final status in [
      AccidentStatus.toMechanic,
      AccidentStatus.beingFixed,
      AccidentStatus.readyForPickup,
      AccidentStatus.completed,
    ]) {
      expect(status.isTruckActive, isFalse);
      expect(status.isLiveTrackingStage, isFalse);
    }
  });
}
