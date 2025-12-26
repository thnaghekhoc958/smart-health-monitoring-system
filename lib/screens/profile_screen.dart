import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/health_provider.dart';
import '../models/user_profile.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _ageController = TextEditingController();
  final _conditionsController = TextEditingController();
  final _medicationsController = TextEditingController();
  final _activityController = TextEditingController();
  final _sleepController = TextEditingController();
  
  String? _selectedGender;
  final List<String> _genderOptions = ['Nam', 'Nữ', 'Khác'];

  @override
  void initState() {
    super.initState();
    _loadCurrentProfile();
  }

  void _loadCurrentProfile() {
    final provider = Provider.of<HealthProvider>(context, listen: false);
    final profile = provider.userProfile;
    
    if (profile != null) {
      if (profile.age != null) _ageController.text = profile.age.toString();
      _selectedGender = profile.gender;
      _conditionsController.text = profile.underlyingConditions ?? '';
      _medicationsController.text = profile.currentMedications ?? '';
      _activityController.text = profile.activityLevel ?? '';
      _sleepController.text = profile.sleepHabits ?? '';
    }
  }

  @override
  void dispose() {
    _ageController.dispose();
    _conditionsController.dispose();
    _medicationsController.dispose();
    _activityController.dispose();
    _sleepController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Thông tin sức khỏe'),
        backgroundColor: Colors.blue.shade700,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.save),
            onPressed: _saveProfile,
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildSectionHeader('Thông tin cơ bản', Icons.person),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _ageController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Tuổi',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.cake),
                      ),
                      validator: (value) {
                        if (value == null || value.isEmpty) return 'Nhập tuổi';
                        final age = int.tryParse(value);
                        if (age == null || age < 1 || age > 120) return 'Không hợp lệ';
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      value: _selectedGender,
                      decoration: const InputDecoration(
                        labelText: 'Giới tính',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.people),
                      ),
                      items: _genderOptions.map((String gender) {
                        return DropdownMenuItem<String>(
                          value: gender,
                          child: Text(gender),
                        );
                      }).toList(),
                      onChanged: (val) => setState(() => _selectedGender = val),
                      validator: (val) => val == null ? 'Chọn giới tính' : null,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),

              _buildSectionHeader('Hồ sơ y tế', Icons.medical_services),
              const SizedBox(height: 16),
              TextFormField(
                controller: _conditionsController,
                decoration: const InputDecoration(
                  labelText: 'Tình trạng bệnh nền',
                  hintText: 'Ví dụ: Cao huyết áp, Tiểu đường...',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.history_edu),
                ),
                maxLines: 2,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _medicationsController,
                decoration: const InputDecoration(
                  labelText: 'Thuốc đang dùng',
                  hintText: 'Ví dụ: Amlodipine 5mg...',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.medication),
                ),
                maxLines: 2,
              ),
              const SizedBox(height: 24),

              _buildSectionHeader('Lối sống', Icons.fitness_center),
              const SizedBox(height: 16),
              TextFormField(
                controller: _activityController,
                decoration: const InputDecoration(
                  labelText: 'Mức độ hoạt động thể chất',
                  hintText: 'Ví dụ: Tập thể dục 3 lần/tuần, Ít vận động...',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.directions_run),
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _sleepController,
                decoration: const InputDecoration(
                  labelText: 'Thói quen ngủ',
                  hintText: 'Ví dụ: Ngủ 7h/ngày, hay thức khuya...',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.bedtime),
                ),
              ),
              
              const SizedBox(height: 32),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _saveProfile,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.blue.shade700,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  child: const Text('Lưu hồ sơ sức khỏe', style: TextStyle(fontSize: 16)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title, IconData icon) {
    return Row(
      children: [
        Icon(icon, color: Colors.blue.shade700),
        const SizedBox(width: 8),
        Text(
          title,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: Colors.blue.shade800,
          ),
        ),
      ],
    );
  }

  void _saveProfile() {
    if (_formKey.currentState!.validate()) {
      final profile = UserProfile(
        age: int.parse(_ageController.text),
        gender: _selectedGender,
        underlyingConditions: _conditionsController.text.trim(),
        currentMedications: _medicationsController.text.trim(),
        activityLevel: _activityController.text.trim(),
        sleepHabits: _sleepController.text.trim(),
      );
      
      Provider.of<HealthProvider>(context, listen: false).updateUserProfile(profile);
      
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Đã cập nhật hồ sơ sức khỏe'),
          backgroundColor: Colors.green,
        ),
      );
    }
  }
}