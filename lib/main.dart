import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:provider/provider.dart';
import 'providers/health_provider.dart';
import 'providers/settings_provider.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

import 'screens/alert_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/monitoring_protocol_screen.dart';
import 'screens/evaluation_screen.dart';
import 'screens/share_report_screen.dart';
import 'services/notification_service.dart';
import 'screens/login_screen.dart';
import 'screens/dashboard_screen.dart';
import 'screens/history_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/splash_screen.dart';
import 'screens/summary_screen.dart';
import 'theme/app_design_system.dart';
import 'providers/bp_monitor_provider.dart';
import 'screens/bp_measure_screen_widget.dart';
import 'services/health_ai.dart';
import 'screens/report_type_selection_screen.dart';
import 'providers/connectivity_provider.dart';
import 'repositories/health_repository.dart'; 

import 'package:intl/date_symbol_data_local.dart';
import 'global_navigator.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('vi_VN', null);
  await Firebase.initializeApp();
  await NotificationService.init();
  await dotenv.load(fileName: ".env");
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<HealthAI?>(
      future: HealthAI.create(),
      builder: (context, snapshot) {
        // Show loading screen while HealthAI is initializing
        if (snapshot.connectionState == ConnectionState.waiting) {
          return MaterialApp(
            debugShowCheckedModeBanner: false,
            home: Scaffold(
              body: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: const [
                    CircularProgressIndicator(),
                    SizedBox(height: 16),
                    Text('Đang khởi tạo AI...'),
                  ],
                ),
              ),
            ),
          );
        }

        // Handle error case
        if (snapshot.hasError) {
          print("LỖI NGHIÊM TRỌNG KHI TẢI TFLITE: ${snapshot.error}");
        }

        // HealthAI is loaded (or failed), create providers
        final healthAI = snapshot.data;
        final healthRepository = HealthRepository();

        return MultiProvider(
          providers: [
            ChangeNotifierProvider(
              create: (_) => HealthProvider(healthAI),
            ),
            ChangeNotifierProvider(create: (_) => ConnectivityProvider(healthRepository)), 
            ChangeNotifierProvider(
              create: (_) => SettingsProvider(),
            ),
            ChangeNotifierProvider(
              create: (_) => BPMonitorProvider(healthAI),
            ),
          ],
          child: Consumer<SettingsProvider>(
            builder: (context, settingsProvider, child) {
              return MaterialApp(
                navigatorKey: navigatorKey,
                debugShowCheckedModeBanner: false,
                title: 'IoT Health App',
                themeMode: settingsProvider.themeMode,
                theme: AppTheme.lightTheme,
                darkTheme: AppTheme.darkTheme,
                initialRoute: '/splash',
                routes: {
                  '/': (_) => const SplashScreen(),
                  '/splash': (_) => const SplashScreen(),
                  '/login': (_) => LoginScreen(),
                  '/dashboard': (_) => DashboardScreen(),
                  '/profile': (_) => const ProfileScreen(),
                  '/protocol': (_) => const MonitoringProtocolScreen(),
                  '/evaluation': (_) => const EvaluationScreen(),
                  '/share_report': (_) => const ShareReportScreen(),
                  '/history': (_) => const HistoryScreen(),
                  '/settings': (_) => const SettingsScreen(),
                  '/summary': (_) => const SummaryScreen(),
                  '/alert': (_) => const AlertScreen(),
                  '/report_type': (_) => const ReportTypeSelectionScreen(),
                },
              );
            },
          ),
        );
      },
    );
  }
}