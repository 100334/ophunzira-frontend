import 'package:flutter/material.dart';
import 'package:ophunzira/teacher/teacher_dashboard.dart';
import 'admin/admin_class_management.dart';
import 'admin/admin_dashboard.dart';
import 'admin/login_screen.dart';
import 'admin/register_learner_screen.dart';
import 'learner/leaner_login_screen.dart';
import 'learner/learners_dashboard.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'School Management',
      // Set learner login as the initial route
      initialRoute: '/learner-login',
      onGenerateRoute: (settings) {
        final args = settings.arguments;

        switch (settings.name) {
          case '/learner-login':
            return MaterialPageRoute(builder: (_) => const LearnerLoginScreen());

          case '/login':
            return MaterialPageRoute(builder: (_) => const LoginScreen());

          case '/learner-dashboard':
            if (args is Map<String, dynamic>) {
              return MaterialPageRoute(builder: (_) => LearnerDashboard(user: args));
            }
            return MaterialPageRoute(builder: (_) => const LearnerLoginScreen());

          case '/teacher-dashboard':
            if (args is Map<String, dynamic>) {
              return MaterialPageRoute(builder: (_) => TeacherDashboard(user: args));
            }
            return MaterialPageRoute(builder: (_) => const LoginScreen());

          case '/admin-dashboard':
            if (args is Map<String, dynamic>) {
              return MaterialPageRoute(builder: (_) => AdminDashboard(user: args));
            }
            return MaterialPageRoute(builder: (_) => const LoginScreen());

          case '/admin-classes':
            if (args is Map<String, dynamic>) {
              return MaterialPageRoute(builder: (_) => AdminClassManagement(user: args));
            }
            return MaterialPageRoute(builder: (_) => const LoginScreen());

          case '/register-learner':
            return MaterialPageRoute(builder: (_) => const RegisterLearnerScreen());

          default:
            debugPrint('Route ${settings.name} not found! Redirecting to Learner Login.');
            return MaterialPageRoute(builder: (_) => const LearnerLoginScreen());
        }
      },
    );
  }
}