import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:admin_classcare/admin/admin_login.dart';
import 'package:admin_classcare/admin/admin_dashboard.dart';
import 'package:admin_classcare/admin/new_reports.dart';

const String _defaultSupabaseUrl =
  'https://sqmsmeivqsnouoldurce.supabase.co';
const String _defaultSupabaseAnonKey =
  'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InNxbXNtZWl2cXNub3VvbGR1cmNlIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NzIxMjI4OTUsImV4cCI6MjA4NzY5ODg5NX0.ztYtSXT2GuLRELPBXk2Zzw6br9sOdO-UkowpSPofW0k';

const String _supabaseUrl =
  String.fromEnvironment('MY_SUPABASE_URL', defaultValue: _defaultSupabaseUrl);
const String _supabaseAnonKey =
  String.fromEnvironment('MY_SUPABASE_KEY', defaultValue: _defaultSupabaseAnonKey);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: _supabaseUrl,
    anonKey: _supabaseAnonKey,
  );
  runApp(const AdminApp());
}

class AdminApp extends StatelessWidget {
  const AdminApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ClassCare Admin Portal',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        primaryColor: const Color(0xFFB23A3A),
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFFB23A3A)),
        fontFamily: 'Kanit',
      ),
      home: const AdminLoginPage(),
      routes: {
        '/login': (context) => const AdminLoginPage(),
        '/dashboard': (context) => AdminDashboard(),
        '/new-reports': (context) => NewReportsPage(), // เมื่อ import ถูก ตัวนี้จะหายแดงครับ
      },
    );
  }
}