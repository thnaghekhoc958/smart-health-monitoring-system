class UserProfile {
  int? age;
  String? gender;
  String? underlyingConditions; // Bệnh nền
  String? currentMedications; // Thuốc đang dùng
  String? activityLevel; // Mức độ hoạt động thể chất (Thấp, Trung bình, Cao)
  String? sleepHabits; // Thói quen ngủ

  UserProfile({
    this.age,
    this.gender,
    this.underlyingConditions,
    this.currentMedications,
    this.activityLevel,
    this.sleepHabits,
  });

  Map<String, dynamic> toJson() {
    return {
      'age': age,
      'gender': gender,
      'underlyingConditions': underlyingConditions,
      'currentMedications': currentMedications,
      'activityLevel': activityLevel,
      'sleepHabits': sleepHabits,
    };
  }

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      age: json['age'],
      gender: json['gender'],
      underlyingConditions: json['underlyingConditions'],
      currentMedications: json['currentMedications'],
      activityLevel: json['activityLevel'],
      sleepHabits: json['sleepHabits'],
    );
  }

  // Aliases for Firestore compatibility
  Map<String, dynamic> toMap() => toJson();
  factory UserProfile.fromMap(Map<String, dynamic> map) => UserProfile.fromJson(map);
}
