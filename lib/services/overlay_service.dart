import 'package:flutter/material.dart';
import 'package:flutter_overlay_window/flutter_overlay_window.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter_phone_direct_caller/flutter_phone_direct_caller.dart';
import 'package:send_message/send_message.dart';
import '../widgets/overlay_floating_assistant.dart';

// Overlay entry point
@pragma("vm:entry-point")
void overlayMain() {
  print('Overlay main function called - starting overlay app');
  runApp(const MaterialApp(
    debugShowCheckedModeBanner: false,
    home: OverlayFloatingAssistant(),
  ));
  print('Overlay app started successfully');
}

class OverlayService {
  static bool _isOverlayActive = false;

  static Future<void> initialize() async {
    try {
      // Set up data listener for overlay communication
      FlutterOverlayWindow.overlayListener.listen((data) {
        print('Overlay data received: $data');
        if (data == 'trigger_emergency') {
          triggerEmergency();
        }
      });
      
      // Check if overlay permission is granted
      bool hasPermission = await FlutterOverlayWindow.isPermissionGranted();
      print('Overlay permission status: $hasPermission');
      
      if (!hasPermission) {
        print('Requesting overlay permission...');
        await FlutterOverlayWindow.requestPermission();
        
        // Check again after requesting
        hasPermission = await FlutterOverlayWindow.isPermissionGranted();
        print('Overlay permission status after request: $hasPermission');
      }
      
      if (hasPermission) {
        print('Overlay permission granted - service initialized');
      } else {
        print('Overlay permission denied - service not fully initialized');
      }
    } catch (e) {
      print('Error initializing overlay service: $e');
      rethrow;
    }
  }

  static Future<void> showFloatingAssistant() async {
    print('showFloatingAssistant called - current state: $_isOverlayActive');
    if (_isOverlayActive) {
      print('Overlay already active, returning');
      return;
    }

    try {
      print('Checking overlay permission...');
      // Check if overlay permission is granted
      bool hasPermission = await FlutterOverlayWindow.isPermissionGranted();
      print('Overlay permission status: $hasPermission');
      
      if (!hasPermission) {
        print('Requesting overlay permission...');
        // Request permission - this will open system settings
        bool? permissionGranted = await FlutterOverlayWindow.requestPermission();
        print('Permission request result: $permissionGranted');
        if (permissionGranted != true) {
          print('Overlay permission denied by user');
          throw Exception('Overlay permission required to show floating assistant');
        }
      }

      print('Showing overlay with configuration...');
      // Show the overlay with proper configuration
      print('Calling FlutterOverlayWindow.showOverlay...');
      await FlutterOverlayWindow.showOverlay(
        height: 150,  // Increased size for better visibility
        width: 150,   // Increased size for better visibility
        alignment: OverlayAlignment.topRight,  // More visible position
        positionGravity: PositionGravity.right,  // Stick to right side
        enableDrag: true,
        flag: OverlayFlag.defaultFlag,  // Use default flag only
        overlayTitle: 'Emergency Assistant',
        overlayContent: 'Tap to expand emergency options',
      );
      print('FlutterOverlayWindow.showOverlay completed');
      _isOverlayActive = true;
      print('Floating assistant overlay shown successfully - state: $_isOverlayActive');
    } catch (e) {
      print('Error showing overlay: $e');
      _isOverlayActive = false;
      rethrow; // Re-throw to let the caller handle the error
    }
  }

  static Future<void> hideFloatingAssistant() async {
    print('hideFloatingAssistant called - current state: $_isOverlayActive');
    if (!_isOverlayActive) {
      print('Overlay not active, returning');
      return;
    }

    try {
      print('Closing overlay...');
      await FlutterOverlayWindow.closeOverlay();
      _isOverlayActive = false;
      print('Overlay closed successfully');
    } catch (e) {
      print('Error hiding overlay: $e');
    }
  }

  static Future<void> triggerEmergency() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final emergencyPhone = prefs.getString('emergency_phone') ?? '';
      final emergencyName = prefs.getString('emergency_name') ?? '';

      if (emergencyPhone.isEmpty) {
        print('No emergency contact set');
        return;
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

      // Make emergency call
      try {
        await FlutterPhoneDirectCaller.callNumber(emergencyPhone);
        print('Emergency call initiated to $emergencyName');
      } catch (e) {
        print('Call failed: $e');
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

      print('Emergency triggered via overlay for $emergencyName');
    } catch (e) {
      print('Error triggering emergency from overlay: $e');
    }
  }

  static bool get isOverlayActive => _isOverlayActive;

  static Future<Map<String, dynamic>> getOverlayStatus() async {
    try {
      bool hasPermission = await FlutterOverlayWindow.isPermissionGranted();
      return {
        'permissionGranted': hasPermission,
        'isOverlayActive': _isOverlayActive,
        'serviceRunning': true,
      };
    } catch (e) {
      return {
        'permissionGranted': false,
        'isOverlayActive': false,
        'serviceRunning': false,
        'error': e.toString(),
      };
    }
  }
}