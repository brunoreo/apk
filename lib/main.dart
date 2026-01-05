
import 'package:flutter/material.dart';
import 'screens/login_page.dart';
import 'screens/home_page.dart';
import 'services/session_manager.dart';
import 'services/notification_service.dart';

void main() async {
  
  WidgetsFlutterBinding.ensureInitialized();
  
  // Initialize Alarms
  await initNotifications();

  // Check if a user session exists
  String? savedUserId = await SessionManager.getUserId();

  runApp(MediGuideApp(startUserId: savedUserId));
}

class MediGuideApp extends StatelessWidget {
  final String? startUserId;
  const MediGuideApp({super.key, this.startUserId});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'MediGuide',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        primarySwatch: Colors.blue,
        useMaterial3: true,
      ),
      // If user exists, go to Home. Otherwise, go to Login.
      home: startUserId != null 
          ? HomePage(userId: startUserId!) 
          : const LoginPage(),
    );
  }
}