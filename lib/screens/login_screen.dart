import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:provider/provider.dart';
import '../providers/health_provider.dart';

class LoginScreen extends StatelessWidget {
  LoginScreen({super.key});
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final GoogleSignIn _googleSignIn = GoogleSignIn();

  Future<void> _signInWithGoogle(BuildContext context) async {
    try {
      final GoogleSignInAccount? googleUser = await _googleSignIn.signIn();
      if (googleUser == null) return; // Người dùng hủy đăng nhập
      final GoogleSignInAuthentication googleAuth = await googleUser.authentication;
      final credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );
      print('Credential: GoogleAuthProvider.credential');
      await _auth.signInWithCredential(credential);
      // Lấy userId từ Firebase
      final user = _auth.currentUser;
      final userId = user?.uid;
      print('userId: $userId');
      if (userId != null) {
        final healthProvider = Provider.of<HealthProvider>(context, listen: false);
        await healthProvider.connectMQTT(userId);
      }
      // Sau khi đăng nhập thành công, chuyển sang màn hình dashboard hoặc màn hình chính
      Navigator.pushReplacementNamed(context, '/dashboard');
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Đăng nhập Google thất bại: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Đăng nhập'),
      ),
      body: Center(
        child: OutlinedButton.icon(
          icon: Image.asset('assets/google_logo.png', height: 24),
          label: Text('Đăng nhập bằng Google'),
          onPressed: () => _signInWithGoogle(context),
        ),
      ),
    );
  }
} 