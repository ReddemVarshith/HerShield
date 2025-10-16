import 'package:flutter/material.dart';
import 'package:hershieldnew/screens/home_screen.dart';
import 'package:hershieldnew/services/background_service.dart';
import 'package:hershieldnew/services/overlay_service.dart';
// Removed overlay assistant widget import
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shake/shake.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter_phone_direct_caller/flutter_phone_direct_caller.dart';
import 'package:send_message/send_message.dart';
import 'package:flutter_overlay_window/flutter_overlay_window.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // Initialize notification channels for background service
  await _initializeNotifications();
  
  await initializeBackgroundService();

  // Notification appears when monitoring starts; no auto-show on app launch
  
  runApp(const MyApp());
}

class ShakeDetectorHandler extends StatefulWidget {
  final Widget child;
  
  const ShakeDetectorHandler({super.key, required this.child});
  
  @override
  State<ShakeDetectorHandler> createState() => _ShakeDetectorHandlerState();
}

class _ShakeDetectorHandlerState extends State<ShakeDetectorHandler> {
  ShakeDetector? _shakeDetector;
  
  @override
  void initState() {
    super.initState();
    _initializeShakeDetector();
  }
  
  void _initializeShakeDetector() {
    _shakeDetector = ShakeDetector.autoStart(
      onPhoneShake: (ShakeEvent event) {
        _triggerEmergencyFromShake();
      },
      minimumShakeCount: 2, // Require 2 shakes to trigger
      shakeSlopTimeMS: 500, // Time between shakes
      shakeCountResetTime: 3000, // Reset after 3 seconds
      shakeThresholdGravity: 2.5, // Sensitivity
    );
  }
  
  Future<void> _triggerEmergencyFromShake() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final emergencyPhone = prefs.getString('emergency_phone') ?? '';
      final emergencyName = prefs.getString('emergency_name') ?? '';
      
      if (emergencyPhone.isEmpty) {
        return; // No emergency contact set
      }
      
      // Get current location
      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      ).timeout(
        const Duration(seconds: 10),
        onTimeout: () async =>
            await Geolocator.getLastKnownPosition() ??
            Position(
              latitude: 0,
              longitude: 0,
              timestamp: DateTime.now(),
              accuracy: 0,
              altitude: 0,
              heading: 0,
              speed: 0,
              speedAccuracy: 0,
              altitudeAccuracy: 0,
              headingAccuracy: 0,
            ),
      );

      // Make emergency call - handle potential background limitations
      try {
        await FlutterPhoneDirectCaller.callNumber(emergencyPhone);
        print('Emergency call initiated to $emergencyName');
      } catch (e) {
        print('Call failed: $e');
        // Even if call fails, SMS will still be sent
      }

      // Send SMS with location
      String message = '🚨 EMERGENCY SOS from Emergency App! '
          'Location: https://maps.google.com/?q=${position.latitude},${position.longitude} '
          'Lat: ${position.latitude}, Long: ${position.longitude}';

      await sendSMS(
        message: message,
        recipients: [emergencyPhone],
        sendDirect: true,
      );
      
      print('Emergency triggered by shake for $emergencyName');
    } catch (e) {
      print('Error triggering emergency from shake: $e');
    }
  }
  
  @override
  void dispose() {
    _shakeDetector?.stopListening();
    super.dispose();
  }
  
  @override
  Widget build(BuildContext context) {
    return widget.child;
  }
}

Future<void> _initializeNotifications() async {
  final flutterLocalNotificationsPlugin = FlutterLocalNotificationsPlugin();
  
  const AndroidInitializationSettings initializationSettingsAndroid =
      AndroidInitializationSettings('@mipmap/ic_launcher');
      
  const InitializationSettings initializationSettings = InitializationSettings(
    android: initializationSettingsAndroid,
  );
  
  await flutterLocalNotificationsPlugin.initialize(
    initializationSettings,
    onDidReceiveNotificationResponse: onNotificationTap,
    onDidReceiveBackgroundNotificationResponse: onNotificationTapBackground,
  );
  
  // Create notification channel for background service
  const AndroidNotificationChannel serviceChannel = AndroidNotificationChannel(
    'emergency_alert_channel', // id
    'Emergency Alert Service', // title
    description: 'Notification channel for emergency alert background service',
    importance: Importance.low,
  );
  
  await flutterLocalNotificationsPlugin
      .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
      ?.createNotificationChannel(serviceChannel);
  
  // Create notification channel for app status
  const AndroidNotificationChannel statusChannel = AndroidNotificationChannel(
    'app_status_channel', // id
    'App Status', // title
    description: 'Notification channel for app status notifications',
    importance: Importance.low,
  );
  
  await flutterLocalNotificationsPlugin
      .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
      ?.createNotificationChannel(statusChannel);

  // Create notification channel for persistent SOS notification
  const AndroidNotificationChannel sosChannel = AndroidNotificationChannel(
    'sos_notification_channel',
    'SOS Notification',
    description: 'Channel for persistent SOS notification',
    importance: Importance.max,
  );

  await flutterLocalNotificationsPlugin
      .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
      ?.createNotificationChannel(sosChannel);
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ShakeDetectorHandler(
      child: MaterialApp(
        title: 'Emergency Alert App',
        theme: ThemeData(
          primarySwatch: Colors.red,
          useMaterial3: true,
        ),
        home: const HomeScreen(),
        debugShowCheckedModeBanner: false,
      ),
    );
  }
}

// Foreground notification tap handler
void onNotificationTap(NotificationResponse response) async {
  try {
    if (response.payload == 'sos') {
      print('SOS notification tapped (foreground)');
      await OverlayService.triggerEmergency();
    }
  } catch (e) {
    print('Error handling notification tap: $e');
  }
}

// Background notification tap handler - must be a top-level entry point
@pragma('vm:entry-point')
void onNotificationTapBackground(NotificationResponse response) async {
  try {
    if (response.payload == 'sos') {
      print('SOS notification tapped (background)');
      // Ensure Flutter binding for background isolate
      WidgetsFlutterBinding.ensureInitialized();
      await OverlayService.triggerEmergency();
    }
  } catch (e) {
    // Background prints may not appear; keep for diagnostics
  }
}
