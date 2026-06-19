class BabyProfile {
  final String id;
  final String name;
  final DateTime birthDate;
  final double currentWeightKg;
  final double currentHeightCm;
  final double currentHeadCircumferenceCm;
  final String? photoUrl;

  BabyProfile({
    required this.id,
    required this.name,
    required this.birthDate,
    required this.currentWeightKg,
    required this.currentHeightCm,
    required this.currentHeadCircumferenceCm,
    this.photoUrl,
  });

  int get ageInMonths {
    final difference = DateTime.now().difference(birthDate);
    return (difference.inDays / 30.4375).floor();
  }

  String get ageText {
    final now = DateTime.now();
    int years = now.year - birthDate.year;
    int months = now.month - birthDate.month;
    int days = now.day - birthDate.day;

    if (days < 0) {
      final prevMonth = DateTime(now.year, now.month, 0);
      days += prevMonth.day;
      months--;
    }

    if (months < 0) {
      months += 12;
      years--;
    }

    final totalMonths = (years * 12) + months;

    if (totalMonths == 0) {
      return '$days ${days == 1 ? "day" : "days"} old';
    } else if (days == 0) {
      return '$totalMonths ${totalMonths == 1 ? "month" : "months"} old';
    } else {
      return '$totalMonths ${totalMonths == 1 ? "month" : "months"}, $days ${days == 1 ? "day" : "days"} old';
    }
  }

  factory BabyProfile.fromMap(Map<String, dynamic> map, String docId) {
    return BabyProfile(
      id: docId,
      name: map['name'] ?? '',
      birthDate: map['birthDate'] != null 
          ? DateTime.tryParse(map['birthDate']) ?? DateTime.now()
          : DateTime.now(),
      currentWeightKg: (map['currentWeightKg'] as num?)?.toDouble() ?? 0.0,
      currentHeightCm: (map['currentHeightCm'] as num?)?.toDouble() ?? 0.0,
      currentHeadCircumferenceCm: (map['currentHeadCircumferenceCm'] as num?)?.toDouble() ?? 0.0,
      photoUrl: map['photoUrl'],
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'birthDate': birthDate.toIso8601String(),
      'currentWeightKg': currentWeightKg,
      'currentHeightCm': currentHeightCm,
      'currentHeadCircumferenceCm': currentHeadCircumferenceCm,
      'photoUrl': photoUrl,
    };
  }
}

class MealLog {
  final String id;
  final String title;
  final DateTime dateTime;
  final List<String> ingredients;
  final String texture; // Pureed, Mashed, BLW (Finger food)
  final String acceptance; // Liked, Neutral, Refused
  final Map<String, double> nutrients; // calories, protein, carbs, fat, iron
  final String? imageUrl;
  final String? refusalNotes;

  MealLog({
    required this.id,
    required this.title,
    required this.dateTime,
    required this.ingredients,
    required this.texture,
    required this.acceptance,
    required this.nutrients,
    this.imageUrl,
    this.refusalNotes,
  });

  MealLog copyWith({
    String? acceptance,
    String? refusalNotes,
    Map<String, double>? nutrients,
  }) {
    return MealLog(
      id: id,
      title: title,
      dateTime: dateTime,
      ingredients: ingredients,
      texture: texture,
      acceptance: acceptance ?? this.acceptance,
      nutrients: nutrients ?? this.nutrients,
      imageUrl: imageUrl,
      refusalNotes: refusalNotes ?? this.refusalNotes,
    );
  }
}

class SymptomLog {
  final String id;
  final DateTime dateTime;
  final String type; // Skin Rash, Spit-up, Colic, Diarrhea, Fussiness
  final String severity; // Mild, Moderate, Severe
  final String notes;

  SymptomLog({
    required this.id,
    required this.dateTime,
    required this.type,
    required this.severity,
    required this.notes,
  });
}

class PlannedMeal {
  final String id;
  final String title;
  final String timeOfDay; // Breakfast, Lunch, Snack, Dinner
  final List<String> ingredients;
  final String texture;
  final Map<String, double> nutrients;
  final bool isCompleted;
  final bool isRefused;
  final String? suggestionReason;
  final double portionEaten; // from 0.0 to 1.0

  PlannedMeal({
    required this.id,
    required this.title,
    required this.timeOfDay,
    required this.ingredients,
    required this.texture,
    required this.nutrients,
    this.isCompleted = false,
    this.isRefused = false,
    this.suggestionReason,
    this.portionEaten = 0.0,
  });

  PlannedMeal copyWith({
    bool? isCompleted,
    bool? isRefused,
    String? title,
    List<String>? ingredients,
    String? texture,
    Map<String, double>? nutrients,
    String? suggestionReason,
    double? portionEaten,
  }) {
    return PlannedMeal(
      id: id,
      title: title ?? this.title,
      timeOfDay: timeOfDay,
      ingredients: ingredients ?? this.ingredients,
      texture: texture ?? this.texture,
      nutrients: nutrients ?? this.nutrients,
      isCompleted: isCompleted ?? this.isCompleted,
      isRefused: isRefused ?? this.isRefused,
      suggestionReason: suggestionReason ?? this.suggestionReason,
      portionEaten: portionEaten ?? this.portionEaten,
    );
  }
}

class GrowthRecord {
  final String? id;
  final DateTime dateTime;
  final double weightKg;
  final double heightCm;
  final double headCircumferenceCm;

  GrowthRecord({
    this.id,
    required this.dateTime,
    required this.weightKg,
    required this.heightCm,
    required this.headCircumferenceCm,
  });
}

class Recipe {
  final String title;
  final String duration;
  final String difficulty;
  final List<String> ingredients;
  final List<String> steps;
  final String textureGuideline;
  final Map<String, double> nutrients;

  Recipe({
    required this.title,
    required this.duration,
    required this.difficulty,
    required this.ingredients,
    required this.steps,
    required this.textureGuideline,
    required this.nutrients,
  });
}

// --- NEW ADVANCED WORKSPACE MODELS ---

class HydrationLog {
  final String id;
  final DateTime dateTime;
  final double amountMl;
  final String type; // Water, Breastmilk, Formula

  HydrationLog({
    required this.id,
    required this.dateTime,
    required this.amountMl,
    required this.type,
  });
}

class TeethingLog {
  final String id;
  final DateTime dateTime;
  final String toothName; // Central Incisor, Lateral Incisor, Canine, Molar
  final String status; // Emerging, Erupted, Painful

  TeethingLog({
    required this.id,
    required this.dateTime,
    required this.toothName,
    required this.status,
  });
}

class StoolLog {
  final String id;
  final DateTime dateTime;
  final String consistency; // Hard/Constipated, Normal, Loose, Watery
  final String color; // Yellow, Green, Brown, Clay-colored
  final bool hasMucus;

  StoolLog({
    required this.id,
    required this.dateTime,
    required this.consistency,
    required this.color,
    required this.hasMucus,
  });
}

class SupplementLog {
  final String id;
  final DateTime dateTime;
  final String name; // Vitamin D, Iron Drops, Probiotics
  final double doseAmount; // drops / ml

  SupplementLog({
    required this.id,
    required this.dateTime,
    required this.name,
    required this.doseAmount,
  });
}
