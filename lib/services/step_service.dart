import 'package:pedometer/pedometer.dart';
import 'package:permission_handler/permission_handler.dart';

class StepService {
  /// Requests activity recognition permission.
  Future<bool> requestPermission() async {
    final status =
        await Permission.activityRecognition.request();

    return status.isGranted;
  }

  /// Checks current permission status.
  Future<PermissionStatus> permissionStatus() async {
    return Permission.activityRecognition.status;
  }

  /// Checks whether permission was permanently denied.
  Future<bool> isPermanentlyDenied() async {
    return Permission.activityRecognition.isPermanentlyDenied;
  }

  /// Opens application settings.
  Future<void> openSettings() async {
    await openAppSettings();
  }

  /// Real-time cumulative step stream from device sensor.
  Stream<StepCount> getStepCountStream() {
    return Pedometer.stepCountStream;
  }

  /// Pedestrian status stream.
  Stream<PedestrianStatus> getPedestrianStatusStream() {
    return Pedometer.pedestrianStatusStream;
  }
}