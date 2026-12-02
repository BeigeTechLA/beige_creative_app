import 'package:integration_test/integration_test.dart';
import 'package:flutter_test/flutter_test.dart';
import '../test/core/notifications/push_notification_service_test.dart'
    as service;

import '../test/core/notifications/notification_tap_router_test.dart'
    as routing;

/// Runs the production parser + tap router + GoRouter widget contract on device.
/// Firebase delivery, OS tray taps and actual process death require the separate
/// Android manual checklist; this suite deliberately makes no delivery claim.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  group('Routing', routing.main);
  group('Service lifecycle', service.main);
}
