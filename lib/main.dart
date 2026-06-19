import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:fl_chart/fl_chart.dart';
import 'package:image_picker/image_picker.dart';
import 'package:firebase_core/firebase_core.dart';
import 'firebase_options.dart';
import 'models/models.dart';
import 'services/ai_service.dart';
import 'dart:math' as math;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'services/cloudinary_service.dart';

String? firebaseInitError;

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    // Automatically retrieve global shared API keys from Firestore settings document
    try {
      final configSnap = await FirebaseFirestore.instance.collection('settings').doc('ai_keys').get();
      if (configSnap.exists) {
        final data = configSnap.data();
        if (data != null) {
          if (data['gemini_api_key'] != null && data['gemini_api_key'].toString().isNotEmpty) {
            AIService.geminiApiKey = data['gemini_api_key'].toString();
          }
          if (data['groq_api_key'] != null && data['groq_api_key'].toString().isNotEmpty) {
            AIService.groqApiKey = data['groq_api_key'].toString();
          }
        }
      }
    } catch (_) {
      // Fallback silently to compile-time or hardcoded API keys
    }
  } catch (e, stackTrace) {
    firebaseInitError = e.toString();
    debugPrint('Firebase initialization failed: $e');
    debugPrint(stackTrace.toString());
  }
  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  // Global Session State
  bool _isLoggedIn = false;

  // Active Baby Profile
  BabyProfile? _baby;
  File? _babyPhoto;

  @override
  void initState() {
    super.initState();
    try {
      if (Firebase.apps.isNotEmpty) {
        FirebaseAuth.instance.authStateChanges().listen((user) {
          if (mounted) {
            setState(() {
              _isLoggedIn = user != null;
              if (user == null) {
                _baby = null;
                _babyPhoto = null;
              }
            });
          }
        });
      }
    } catch (_) {}
  }

  void _logout() async {
    try {
      if (Firebase.apps.isNotEmpty) {
        await FirebaseAuth.instance.signOut();
        await GoogleSignIn().signOut();
      }
    } catch (_) {}
    if (mounted) {
      setState(() {
        _isLoggedIn = false;
        _baby = null;
        _babyPhoto = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'NuBaby',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF1A73E8), // Google Blue
          brightness: Brightness.light,
          primary: const Color(0xFF1A73E8),
          secondary: const Color(0xFF1E8E3E), // Google Green
          tertiary: const Color(0xFFF9AB00),
          error: const Color(0xFFD93025),
          surface: const Color(0xFFF8F9FA),
        ),
        inputDecorationTheme: InputDecorationTheme(
          contentPadding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          labelStyle: const TextStyle(height: 1.1),
          floatingLabelStyle: const TextStyle(height: 1.1),
        ),
      ),
      home: _getHomeRoute(),
    );
  }

  Widget _getHomeRoute() {
    if (!_isLoggedIn) {
      return const AuthPage();
    }
    if (_baby == null) {
      return BabySelectionPage(
        onBabySelected: (baby, photo) {
          setState(() {
            _baby = baby;
            _babyPhoto = photo;
          });
        },
        onLogout: _logout,
      );
    }
    return MainTabController(
      baby: _baby!,
      babyPhoto: _babyPhoto,
      onLogout: _logout,
      onSwitchBaby: () {
        setState(() {
          _baby = null;
          _babyPhoto = null;
        });
      },
    );
  }
}

// ------------------------------------
// AUTHENTICATION SCREEN
// ------------------------------------
class AuthPage extends StatefulWidget {
  const AuthPage({super.key});

  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  bool _isLoading = false;

  Future<void> _signInWithGoogle() async {
    if (Firebase.apps.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Firebase is not initialized: ${firebaseInitError ?? "Unknown configuration error. (Try a full app rebuild / restart)"}'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 8),
          ),
        );
      }
      return;
    }
    setState(() {
      _isLoading = true;
    });
    try {
      if (kIsWeb) {
        final GoogleAuthProvider googleProvider = GoogleAuthProvider();
        await FirebaseAuth.instance.signInWithPopup(googleProvider);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('test successful'),
              backgroundColor: Colors.green,
              duration: Duration(seconds: 3),
            ),
          );
        }
      } else {
        final GoogleSignIn googleSignIn = GoogleSignIn();
        final GoogleSignInAccount? googleUser = await googleSignIn.signIn();
        if (googleUser != null) {
          final GoogleSignInAuthentication googleAuth = await googleUser.authentication;
          final OAuthCredential credential = GoogleAuthProvider.credential(
            accessToken: googleAuth.accessToken,
            idToken: googleAuth.idToken,
          );
          await FirebaseAuth.instance.signInWithCredential(credential);
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('test successful'),
                backgroundColor: Colors.green,
                duration: Duration(seconds: 3),
              ),
            );
          }
        } else {
          setState(() {
            _isLoading = false;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Google Sign-In failed: $e'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 4),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: LayoutBuilder(
        builder: (context, constraints) {
          return SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: constraints.maxHeight,
              ),
              child: IntrinsicHeight(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 36.0),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Spacer(),
                      Image.asset(
                        'assets/baby_logo.png',
                        height: 100,
                        width: 100,
                        errorBuilder: (context, error, stackTrace) {
                          return const Icon(Icons.child_care_rounded, size: 100, color: Color(0xFF1A73E8));
                        },
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'NuBaby',
                        style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, letterSpacing: -0.5),
                      ),
                      Text(
                        'AI-Powered Pediatric Nutrition Tracker',
                        style: TextStyle(color: Colors.grey[600], fontSize: 14),
                      ),
                      const SizedBox(height: 24),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: Colors.grey[200]!, width: 1),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.03),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Column(
                          children: [
                            _buildFeatureRow(
                              Icons.analytics_outlined,
                              'WHO Percentiles Tracker',
                              'Monitor baby\'s height, weight, and head development.',
                            ),
                            const Divider(height: 16),
                            _buildFeatureRow(
                              Icons.psychology_outlined,
                              'AI Nutrition Advisor',
                              'Personalized smart recipes and feeding suggestions.',
                            ),
                            const Divider(height: 16),
                            _buildFeatureRow(
                              Icons.favorite_outline,
                              'Health & Meal Logging',
                              'Easily track nutrition, teething, stool, and supplements.',
                            ),
                            const Divider(height: 16),
                            _buildFeatureRow(
                              Icons.auto_awesome_outlined,
                              'Refusal Adaptation',
                              'Intelligent response flows when baby rejects textures or foods.',
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4.0),
                        child: SizedBox(
                          width: double.infinity,
                          child: _isLoading
                              ? const Center(child: CircularProgressIndicator())
                              : OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(vertical: 16),
                                    side: BorderSide(color: Colors.grey[400]!, width: 1.5),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
                                  ),
                                  onPressed: _signInWithGoogle,
                                  icon: Image.asset(
                                    'assets/google_logo.png',
                                    height: 20,
                                    width: 20,
                                    errorBuilder: (context, error, stackTrace) {
                                      return const GoogleLogo(size: 20);
                                    },
                                  ),
                                  label: const Text('Continue with Google', style: TextStyle(color: Colors.black87, fontWeight: FontWeight.bold, fontSize: 15)),
                                ),
                        ),
                      ),
                      const Spacer(),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildFeatureRow(IconData icon, String title, String description) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 22, color: const Color(0xFF1A73E8)),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.black87),
              ),
              const SizedBox(height: 2),
              Text(
                description,
                style: TextStyle(fontSize: 11, color: Colors.grey[600]),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ------------------------------------
// CHILD DETAILS SETUP WIZARD (ONBOARDING)
// ------------------------------------
class OnboardingPage extends StatefulWidget {
  final Function(BabyProfile, File?) onOnboardSuccess;

  const OnboardingPage({super.key, required this.onOnboardSuccess});

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  int _currentStep = 0;
  bool _isSubmitting = false;

  // Controllers
  final _nameController = TextEditingController();
  final _weightController = TextEditingController();
  final _heightController = TextEditingController();
  final _headController = TextEditingController();

  DateTime _birthDate = DateTime.now().subtract(const Duration(days: 180));
  String _gender = 'Boy';
  File? _profilePhoto;

  Future<void> _pickImage() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.gallery);
    if (picked != null) {
      setState(() {
        _profilePhoto = File(picked.path);
      });
    }
  }

  void _finishOnboarding() {
    if (_isSubmitting) return;
    if (_nameController.text.isEmpty ||
        _weightController.text.isEmpty ||
        _heightController.text.isEmpty ||
        _headController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please complete all profile details.')),
      );
      return;
    }

    setState(() {
      _isSubmitting = true;
    });

    final profile = BabyProfile(
      id: '',
      name: _nameController.text,
      birthDate: _birthDate,
      currentWeightKg: double.tryParse(_weightController.text) ?? 7.5,
      currentHeightCm: double.tryParse(_heightController.text) ?? 66.0,
      currentHeadCircumferenceCm: double.tryParse(_headController.text) ?? 42.0,
    );

    widget.onOnboardSuccess(profile, _profilePhoto);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Child Profile Setup', style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: Stepper(
        type: StepperType.vertical,
        currentStep: _currentStep,
        onStepContinue: () {
          if (_currentStep < 2) {
            setState(() => _currentStep++);
          } else {
            _finishOnboarding();
          }
        },
        onStepCancel: () {
          if (_currentStep > 0) {
            setState(() => _currentStep--);
          }
        },
        steps: [
          // Step 1: Basic Identity
          Step(
            isActive: _currentStep >= 0,
            title: const Text('Baby Details'),
            content: Column(
              children: [
                 TextField(
                  controller: _nameController,
                  decoration: const InputDecoration(
                    labelText: 'Baby\'s Name',
                  ),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  initialValue: _gender,
                  decoration: const InputDecoration(labelText: 'Gender'),
                  items: const [
                    DropdownMenuItem(value: 'Boy', child: Text('Boy')),
                    DropdownMenuItem(value: 'Girl', child: Text('Girl')),
                    DropdownMenuItem(value: 'Other', child: Text('Prefer not to say')),
                  ],
                  onChanged: (val) => setState(() => _gender = val!),
                ),
                const SizedBox(height: 16),
                ListTile(
                  title: Text('Birthdate: ${_birthDate.day}/${_birthDate.month}/${_birthDate.year}'),
                  trailing: const Icon(Icons.calendar_today),
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: _birthDate,
                      firstDate: DateTime.now().subtract(const Duration(days: 730)),
                      lastDate: DateTime.now(),
                    );
                    if (picked != null) {
                      setState(() => _birthDate = picked);
                    }
                  },
                ),
              ],
            ),
          ),
          // Step 2: Growth parameters
          Step(
            isActive: _currentStep >= 1,
            title: const Text('Growth Parameters'),
            content: Column(
              children: [
                TextField(
                  controller: _weightController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Weight (kg)'),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _heightController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Height (cm)'),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _headController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Head Circumference (cm)'),
                ),
              ],
            ),
          ),
          // Step 3: Photo Upload
          Step(
            isActive: _currentStep >= 2,
            title: const Text('Profile Photo'),
            content: Column(
              children: [
                Center(
                  child: _profilePhoto == null
                      ? Container(
                          height: 120,
                          width: 120,
                          decoration: BoxDecoration(color: Colors.grey[200], shape: BoxShape.circle),
                          child: const Icon(Icons.face_retouching_natural, size: 48, color: Colors.grey),
                        )
                      : CircleAvatar(
                          radius: 60,
                          backgroundImage: FileImage(_profilePhoto!),
                        ),
                ),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: _pickImage,
                  icon: const Icon(Icons.image),
                  label: const Text('Choose Photo from Gallery'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------
// TAB VIEW ROUTING SYSTEM
// ------------------------------------
class MainTabController extends StatefulWidget {
  final BabyProfile baby;
  final File? babyPhoto;
  final VoidCallback onLogout;
  final VoidCallback onSwitchBaby;

  const MainTabController({
    super.key,
    required this.baby,
    this.babyPhoto,
    required this.onLogout,
    required this.onSwitchBaby,
  });

  @override
  State<MainTabController> createState() => _MainTabControllerState();
}

class _MainTabControllerState extends State<MainTabController> {
  int _selectedIndex = 0;

  final List<PlannedMeal> _defaultPlannedMeals = [
    PlannedMeal(
      id: 'p1',
      title: 'Fortified Oats & Pear Smash',
      timeOfDay: 'Breakfast',
      ingredients: ['Oats', 'Pear', 'Formula'],
      texture: 'Thin Puree',
      nutrients: {'calories': 130, 'protein': 3.2, 'carbs': 23, 'fat': 1.5, 'iron': 4.9},
      suggestionReason: 'Fills vital iron gaps for the active 7-month milestones.',
    ),
  ];

  Stream<List<MealLog>> _getMealLogsStream(DocumentReference babyRef) {
    return babyRef.collection('meals').orderBy('dateTime', descending: true).snapshots().map((snap) {
      if (snap.docs.isEmpty) {
        return const [];
      }
      return snap.docs.map((doc) {
        final data = doc.data();
        return MealLog(
          id: doc.id,
          title: data['title'] ?? '',
          dateTime: data['dateTime'] != null ? DateTime.tryParse(data['dateTime']) ?? DateTime.now() : DateTime.now(),
          ingredients: List<String>.from(data['ingredients'] ?? []),
          texture: data['texture'] ?? '',
          acceptance: data['acceptance'] ?? 'Neutral',
          nutrients: Map<String, dynamic>.from(data['nutrients'] ?? {}).map((k, v) => MapEntry(k, (v as num).toDouble())),
          imageUrl: data['imageUrl'],
          refusalNotes: data['refusalNotes'],
        );
      }).toList();
    });
  }

  Stream<List<SymptomLog>> _getSymptomLogsStream(DocumentReference babyRef) {
    return babyRef.collection('symptoms').orderBy('dateTime', descending: true).snapshots().map((snap) {
      return snap.docs.map((doc) {
        final data = doc.data();
        return SymptomLog(
          id: doc.id,
          dateTime: data['dateTime'] != null ? DateTime.tryParse(data['dateTime']) ?? DateTime.now() : DateTime.now(),
          type: data['type'] ?? '',
          severity: data['severity'] ?? 'Mild',
          notes: data['notes'] ?? '',
        );
      }).toList();
    });
  }

  Stream<List<PlannedMeal>> _getPlannedMealsStream(DocumentReference babyRef) {
    return babyRef.collection('planned_meals').snapshots().map((snap) {
      if (snap.docs.isEmpty) return _defaultPlannedMeals;
      return snap.docs.map((doc) {
        final data = doc.data();
        final isCompleted = data['isCompleted'] ?? false;
        final isRefused = data['isRefused'] ?? false;
        return PlannedMeal(
          id: doc.id,
          title: data['title'] ?? '',
          timeOfDay: data['timeOfDay'] ?? '',
          ingredients: List<String>.from(data['ingredients'] ?? []),
          texture: data['texture'] ?? '',
          nutrients: Map<String, dynamic>.from(data['nutrients'] ?? {}).map((k, v) => MapEntry(k, (v as num).toDouble())),
          isCompleted: isCompleted,
          isRefused: isRefused,
          suggestionReason: data['suggestionReason'],
          portionEaten: (data['portionEaten'] as num?)?.toDouble() ?? (isCompleted && !isRefused ? 1.0 : 0.0),
        );
      }).toList();
    });
  }

  Stream<List<StoolLog>> _getStoolLogsStream(DocumentReference babyRef) {
    return babyRef.collection('stools').orderBy('dateTime', descending: true).snapshots().map((snap) {
      return snap.docs.map((doc) {
        final data = doc.data();
        return StoolLog(
          id: doc.id,
          dateTime: data['dateTime'] != null ? DateTime.tryParse(data['dateTime']) ?? DateTime.now() : DateTime.now(),
          consistency: data['consistency'] ?? 'Normal',
          color: data['color'] ?? 'Brown',
          hasMucus: data['hasMucus'] ?? false,
        );
      }).toList();
    });
  }

  Stream<List<GrowthRecord>> _getGrowthRecordsStream(DocumentReference babyRef) {
    return babyRef.collection('growth').orderBy('dateTime', descending: false).snapshots().map((snap) {
      if (snap.docs.isEmpty) {
        return [
          GrowthRecord(
            id: null,
            dateTime: widget.baby.birthDate,
            weightKg: widget.baby.currentWeightKg,
            heightCm: widget.baby.currentHeightCm,
            headCircumferenceCm: widget.baby.currentHeadCircumferenceCm,
          )
        ];
      }
      return snap.docs.map((doc) {
        final data = doc.data();
        return GrowthRecord(
          id: doc.id,
          dateTime: data['dateTime'] != null ? DateTime.tryParse(data['dateTime']) ?? DateTime.now() : DateTime.now(),
          weightKg: (data['weightKg'] as num?)?.toDouble() ?? 0.0,
          heightCm: (data['heightCm'] as num?)?.toDouble() ?? 0.0,
          headCircumferenceCm: (data['headCircumferenceCm'] as num?)?.toDouble() ?? 0.0,
        );
      }).toList();
    });
  }

  Stream<List<TeethingLog>> _getTeethingLogsStream(DocumentReference babyRef) {
    return babyRef.collection('teething').orderBy('dateTime', descending: true).snapshots().map((snap) {
      return snap.docs.map((doc) {
        final data = doc.data();
        return TeethingLog(
          id: doc.id,
          dateTime: data['dateTime'] != null ? DateTime.tryParse(data['dateTime']) ?? DateTime.now() : DateTime.now(),
          toothName: data['toothName'] ?? '',
          status: data['status'] ?? '',
        );
      }).toList();
    });
  }

  void _onMealLogged(DocumentReference babyRef, MealLog log) async {
    await babyRef.collection('meals').add({
      'title': log.title,
      'dateTime': log.dateTime.toIso8601String(),
      'ingredients': log.ingredients,
      'texture': log.texture,
      'acceptance': log.acceptance,
      'nutrients': log.nutrients,
      'imageUrl': log.imageUrl,
      'refusalNotes': log.refusalNotes,
    });
  }

  void _onMealLogRemoved(DocumentReference babyRef, String logId) async {
    await babyRef.collection('meals').doc(logId).delete();
  }

  void _onSymptomLogged(DocumentReference babyRef, SymptomLog log) async {
    await babyRef.collection('symptoms').add({
      'dateTime': log.dateTime.toIso8601String(),
      'type': log.type,
      'severity': log.severity,
      'notes': log.notes,
    });
  }

  void _onSymptomRemoved(DocumentReference babyRef, String symptomId) async {
    await babyRef.collection('symptoms').doc(symptomId).delete();
  }

  void _onStoolLogged(DocumentReference babyRef, StoolLog log) async {
    await babyRef.collection('stools').add({
      'dateTime': log.dateTime.toIso8601String(),
      'consistency': log.consistency,
      'color': log.color,
      'hasMucus': log.hasMucus,
    });
  }

  void _onRecordAdded(DocumentReference babyRef, GrowthRecord log) async {
    await babyRef.collection('growth').add({
      'dateTime': log.dateTime.toIso8601String(),
      'weightKg': log.weightKg,
      'heightCm': log.heightCm,
      'headCircumferenceCm': log.headCircumferenceCm,
    });
  }

  void _onTeethAdded(DocumentReference babyRef, TeethingLog log) async {
    await babyRef.collection('teething').add({
      'dateTime': log.dateTime.toIso8601String(),
      'toothName': log.toothName,
      'status': log.status,
    });
  }

  void _onMealCompleted(DocumentReference babyRef, List<PlannedMeal> currentMeals, int index, double portion) async {
    final meal = currentMeals[index];
    if (meal.isCompleted) return;

    if (meal.id.startsWith('p')) {
      await babyRef.collection('planned_meals').doc(meal.id).set({
        'title': meal.title,
        'timeOfDay': meal.timeOfDay,
        'ingredients': meal.ingredients,
        'texture': meal.texture,
        'nutrients': meal.nutrients,
        'isCompleted': true,
        'isRefused': meal.isRefused,
        'suggestionReason': meal.suggestionReason,
        'portionEaten': portion,
      });
    } else {
      await babyRef.collection('planned_meals').doc(meal.id).update({
        'isCompleted': true,
        'portionEaten': portion,
      });
    }

    final scaledNutrients = meal.nutrients.map((k, v) => MapEntry(k, v * portion));

    await babyRef.collection('meals').add({
      'title': meal.title,
      'dateTime': DateTime.now().toIso8601String(),
      'ingredients': meal.ingredients,
      'texture': meal.texture,
      'acceptance': 'Liked',
      'nutrients': scaledNutrients,
      'portionEaten': portion,
    });
  }

  void _onMealReplaced(DocumentReference babyRef, List<PlannedMeal> currentMeals, int index, PlannedMeal newMeal) async {
    final meal = currentMeals[index];
    await babyRef.collection('planned_meals').doc(meal.id).set({
      'title': newMeal.title,
      'timeOfDay': newMeal.timeOfDay,
      'ingredients': newMeal.ingredients,
      'texture': newMeal.texture,
      'nutrients': newMeal.nutrients,
      'isCompleted': newMeal.isCompleted,
      'isRefused': newMeal.isRefused,
      'suggestionReason': newMeal.suggestionReason,
    });
  }

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      return const Scaffold(body: Center(child: Text('Please log in again.')));
    }
    final babyRef = FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('babies')
        .doc(widget.baby.id);

    return StreamBuilder<DocumentSnapshot>(
      stream: babyRef.snapshots(),
      builder: (context, babySnap) {
        if (!babySnap.hasData || !babySnap.data!.exists) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        final babyData = babySnap.data!.data() as Map<String, dynamic>;
        final currentBaby = BabyProfile.fromMap(babyData, babySnap.data!.id);

        return StreamBuilder<List<MealLog>>(
          stream: _getMealLogsStream(babyRef),
          builder: (context, mealSnap) {
            final mealLogs = mealSnap.data ?? [];
            return StreamBuilder<List<SymptomLog>>(
              stream: _getSymptomLogsStream(babyRef),
              builder: (context, symptomSnap) {
                final symptomLogs = symptomSnap.data ?? [];
                return StreamBuilder<List<PlannedMeal>>(
                  stream: _getPlannedMealsStream(babyRef),
                  builder: (context, plannedSnap) {
                    final plannedMeals = plannedSnap.data ?? _defaultPlannedMeals;
                    return StreamBuilder<List<StoolLog>>(
                      stream: _getStoolLogsStream(babyRef),
                      builder: (context, stoolSnap) {
                        final stoolLogs = stoolSnap.data ?? [];
                        return StreamBuilder<List<GrowthRecord>>(
                          stream: _getGrowthRecordsStream(babyRef),
                          builder: (context, growthSnap) {
                            final growthRecords = growthSnap.data ?? [
                              GrowthRecord(
                                dateTime: currentBaby.birthDate,
                                weightKg: currentBaby.currentWeightKg,
                                heightCm: currentBaby.currentHeightCm,
                                headCircumferenceCm: currentBaby.currentHeadCircumferenceCm,
                              )
                            ];
                            return StreamBuilder<List<TeethingLog>>(
                              stream: _getTeethingLogsStream(babyRef),
                              builder: (context, teethSnap) {
                                final teethingLogs = teethSnap.data ?? [];
                                final avoidFoods = symptomLogs
                                    .where((log) => log.type.startsWith('Avoid Food: '))
                                    .map((log) => log.type.replaceFirst('Avoid Food: ', '').trim().toLowerCase())
                                    .toList();

                                final filteredPlannedMeals = plannedMeals.where((meal) {
                                  return !meal.ingredients.any((ingredient) {
                                    final ingLower = ingredient.toLowerCase();
                                    return avoidFoods.any((avoid) => ingLower.contains(avoid) || avoid.contains(ingLower));
                                  });
                                }).toList();

                                final List<Widget> screens = [
                                  GoogleDashboardScreen(
                                    baby: currentBaby,
                                    babyPhoto: widget.babyPhoto,
                                    mealLogs: mealLogs,
                                    mealLogsStream: _getMealLogsStream(babyRef),
                                    symptomLogs: symptomLogs,
                                    plannedMeals: filteredPlannedMeals,
                                    onMealLogged: (log) => _onMealLogged(babyRef, log),
                                    onLogout: widget.onLogout,
                                    onSwitchBaby: widget.onSwitchBaby,
                                    onMealLogRemoved: (logId) => _onMealLogRemoved(babyRef, logId),
                                    babyRef: babyRef,
                                  ),
                                  GooglePlannerScreen(
                                    baby: currentBaby,
                                    symptomLogs: symptomLogs,
                                    mealLogs: mealLogs,
                                    mealLogsStream: _getMealLogsStream(babyRef),
                                    babyRef: babyRef,
                                    plannedMeals: filteredPlannedMeals,
                                    plannedMealsStream: _getPlannedMealsStream(babyRef),
                                    onMealReplaced: (idx, meal) => _onMealReplaced(babyRef, filteredPlannedMeals, idx, meal),
                                    onMealCompleted: (idx, portion) => _onMealCompleted(babyRef, filteredPlannedMeals, idx, portion),
                                    babyAgeMonths: currentBaby.ageInMonths,
                                  ),
                                  GoogleRecipeScreen(babyAgeMonths: currentBaby.ageInMonths),
                                  GoogleAllergyScreen(
                                    babyRef: babyRef,
                                    meals: mealLogs,
                                    symptomLogs: symptomLogs,
                                    stoolLogs: stoolLogs,
                                    onSymptomLogged: (sym) => _onSymptomLogged(babyRef, sym),
                                    onStoolLogged: (st) => _onStoolLogged(babyRef, st),
                                    onSymptomRemoved: (id) => _onSymptomRemoved(babyRef, id),
                                  ),
                                  GoogleGrowthScreen(
                                    baby: currentBaby,
                                    babyPhoto: widget.babyPhoto,
                                    babyRef: babyRef,
                                    records: growthRecords,
                                    teethingLogs: teethingLogs,
                                    mealLogs: mealLogs,
                                    symptomLogs: symptomLogs,
                                    onRecordAdded: (r) => _onRecordAdded(babyRef, r),
                                    onTeethAdded: (t) => _onTeethAdded(babyRef, t),
                                  ),
                                ];

                                return Scaffold(
                                  body: screens[_selectedIndex],
                                  bottomNavigationBar: NavigationBar(
                                    selectedIndex: _selectedIndex,
                                    onDestinationSelected: (index) => setState(() => _selectedIndex = index),
                                    destinations: const [
                                      NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
                                      NavigationDestination(icon: Icon(Icons.calendar_today_outlined), selectedIcon: Icon(Icons.calendar_today), label: 'Planner'),
                                      NavigationDestination(icon: Icon(Icons.restaurant_outlined), selectedIcon: Icon(Icons.restaurant), label: 'AI Recipes'),
                                      NavigationDestination(icon: Icon(Icons.shield_outlined), selectedIcon: Icon(Icons.shield), label: 'Allergies'),
                                      NavigationDestination(icon: Icon(Icons.account_circle_outlined), selectedIcon: Icon(Icons.account_circle), label: 'Profile'),
                                    ],
                                  ),
                                );
                              },
                            );
                          },
                        );
                      },
                    );
                  },
                );
              },
            );
          },
        );
      },
    );
  }
}

// ------------------------------------
// GOOGLE DASHBOARD SCREEN
// ------------------------------------
class GoogleDashboardScreen extends StatefulWidget {
  final BabyProfile baby;
  final File? babyPhoto;
  final List<MealLog> mealLogs;
  final Stream<List<MealLog>> mealLogsStream;
  final List<SymptomLog> symptomLogs;
  final List<PlannedMeal> plannedMeals;
  final Function(MealLog) onMealLogged;
  final VoidCallback onLogout;
  final VoidCallback onSwitchBaby;
  final Function(String) onMealLogRemoved;
  final DocumentReference babyRef;

  const GoogleDashboardScreen({
    super.key,
    required this.baby,
    this.babyPhoto,
    required this.mealLogs,
    required this.mealLogsStream,
    required this.symptomLogs,
    required this.plannedMeals,
    required this.onMealLogged,
    required this.onLogout,
    required this.onSwitchBaby,
    required this.onMealLogRemoved,
    required this.babyRef,
  });

  @override
  State<GoogleDashboardScreen> createState() => _GoogleDashboardScreenState();
}

class _GoogleDashboardScreenState extends State<GoogleDashboardScreen> {
  final TextEditingController _textController = TextEditingController();
  bool _isAnalyzing = false;
  bool _isLoadingInsights = false;
  String _aiInsightsText = "";
  Map<String, dynamic> _allergenAlert = {};

  @override
  void initState() {
    super.initState();
    _fetchAIAllergen();
    _fetchPediatricInsights();
  }

  @override
  void didUpdateWidget(covariant GoogleDashboardScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.baby.id != widget.baby.id) {
      _fetchAIAllergen();
      _fetchPediatricInsights();
    } else if (oldWidget.plannedMeals != widget.plannedMeals ||
        oldWidget.mealLogs != widget.mealLogs ||
        oldWidget.symptomLogs != widget.symptomLogs) {
      _fetchAIAllergen();
    }
  }

  void _fetchPediatricInsights() async {
    if (!mounted) return;
    setState(() {
      _isLoadingInsights = true;
    });

    try {
      final doc = await widget.babyRef.collection('insights').doc('pediatric_advice').get();
      if (doc.exists && doc.data() != null) {
        final data = doc.data()!;
        final text = data['text'] as String?;
        final timeStr = data['time'] as String?;
        if (text != null && timeStr != null) {
          final time = DateTime.tryParse(timeStr);
          if (time != null && DateTime.now().difference(time).inHours < 24) {
            if (mounted) {
              setState(() {
                _aiInsightsText = text;
                _isLoadingInsights = false;
              });
            }
            return;
          }
        }
      }
    } catch (_) {}

    final skippedMeals = widget.plannedMeals
        .where((m) => m.isRefused)
        .map((m) => m.title)
        .toList();

    final insights = await AIService.generatePediatricInsights(
      babyName: widget.baby.name,
      ageMonths: widget.baby.ageInMonths,
      weightKg: widget.baby.currentWeightKg,
      heightCm: widget.baby.currentHeightCm,
      bmi: _bmi,
      bmiStatus: _bmiStatus,
      skippedMeals: skippedMeals,
    );

    try {
      await widget.babyRef.collection('insights').doc('pediatric_advice').set({
        'text': insights,
        'time': DateTime.now().toIso8601String(),
      });
    } catch (_) {}

    if (mounted) {
      setState(() {
        _aiInsightsText = insights;
        _isLoadingInsights = false;
      });
    }
  }

  void _fetchAIAllergen() async {
    final result = await AIService.correlateAllergies(
      meals: widget.mealLogs,
      symptoms: widget.symptomLogs,
    );
    if (mounted) setState(() => _allergenAlert = result);
  }

  void _submitTextLog() async {
    if (_textController.text.trim().isEmpty) return;
    setState(() => _isAnalyzing = true);
    final text = _textController.text;
    _textController.clear();
    final meal = await AIService.parseMealText(text);
    widget.onMealLogged(meal);
    setState(() => _isAnalyzing = false);
    _fetchAIAllergen();
  }

  double get _bmi {
    if (widget.baby.currentHeightCm <= 0) return 0.0;
    final heightM = widget.baby.currentHeightCm / 100.0;
    return widget.baby.currentWeightKg / (heightM * heightM);
  }

  String get _bmiStatus {
    final val = _bmi;
    if (val <= 0) return 'Unknown';
    if (val < 13.5) return 'Low Weight';
    if (val > 18.0) return 'High Weight';
    return 'Healthy Weight';
  }


  Widget _buildPediatricInsightsCard() {
    // Check if any planned meal today was skipped/refused
    PlannedMeal? skippedPlanned;
    for (var m in widget.plannedMeals) {
      if (m.isRefused) {
        skippedPlanned = m;
        break;
      }
    }

    String heading = "Daily Pediatric Insights";
    Color cardColor = const Color(0xFFE8F0FE);
    Color textColor = const Color(0xFF1A73E8);
    IconData icon = Icons.lightbulb_outline;

    if (skippedPlanned != null) {
      heading = "Alternative Suggestions";
      cardColor = const Color(0xFFFCE8E6);
      textColor = const Color(0xFFD93025);
      icon = Icons.warning_amber_rounded;
    }

    // Fallback static text if AI insights are loading or empty
    String adviceText = _aiInsightsText;
    if (adviceText.isEmpty) {
      if (skippedPlanned != null) {
        adviceText = "${widget.baby.name} skipped ${skippedPlanned.title} today. We suggest offering avocado mixed with formula, warm milk for hydration, and keeping textures smooth.";
      } else {
        // General BMI and Age suggestions
        final status = _bmiStatus;
        if (status == 'Low Weight') {
          adviceText = "${widget.baby.name}'s BMI is low. We suggest adding healthy oils to vegetable purees and offering regular 60g portions.";
        } else if (status == 'High Weight') {
          adviceText = "${widget.baby.name}'s BMI is high. We suggest offering fresh steamed vegetable sticks and keeping meals fully natural.";
        } else {
          adviceText = "${widget.baby.name}'s BMI is healthy. We suggest a target solid quantity of 75g per meal with age-appropriate consistency.";
        }
      }
    } else {
      // Clean AI insight: remove asterisks, bullet points, and newlines, and pick the first single solid suggestion sentence.
      adviceText = adviceText
          .replaceAll(RegExp(r'[\*\#•\-\r\n\t]'), ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      if (adviceText.contains('.')) {
        adviceText = adviceText.split('.').first + '.';
      }
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: textColor.withValues(alpha: 0.1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(icon, color: textColor),
                  const SizedBox(width: 8),
                  Text(
                    heading,
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: textColor),
                  ),
                ],
              ),
              if (_isLoadingInsights)
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF1A73E8)),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            adviceText,
            style: const TextStyle(fontSize: 13, color: Colors.black87, height: 1.4),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 72,
        title: Row(
          children: [
            widget.baby.photoUrl != null && (widget.baby.photoUrl!.startsWith('http://') || widget.baby.photoUrl!.startsWith('https://'))
                ? CircleAvatar(
                    backgroundImage: NetworkImage(widget.baby.photoUrl!),
                  )
                : (widget.babyPhoto == null
                    ? const CircleAvatar(
                        backgroundColor: Color(0xFFE8F0FE),
                        child: Icon(Icons.face, color: Color(0xFF1A73E8)),
                      )
                    : CircleAvatar(
                        backgroundImage: FileImage(widget.babyPhoto!),
                      )),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    widget.baby.name,
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, height: 1.2),
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                  ),
                  Text(widget.baby.ageText, style: TextStyle(color: Colors.grey[600], fontSize: 12, height: 1.2)),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Switch Baby',
            icon: const Icon(Icons.child_care_rounded),
            onPressed: widget.onSwitchBaby,
          ),
          IconButton(
            tooltip: 'Log Out',
            icon: const Icon(Icons.logout),
            onPressed: widget.onLogout,
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            if (_isAnalyzing)
              _buildAlertCard('AI Scanner extracting meal logs...', const Color(0xFFE8F0FE), const Color(0xFF1A73E8))
            else if (_allergenAlert.isNotEmpty && _allergenAlert['riskLevel'] != 'Low')
              _buildAlertCard('Sensitivity Match: ${_allergenAlert['recommendation']}', const Color(0xFFFCE8E6), const Color(0xFFD93025)),

            const SizedBox(height: 16),
            _buildPediatricInsightsCard(),
            const SizedBox(height: 16),

            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Type what ${widget.baby.name} ate other than plan', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _textController,
                      decoration: InputDecoration(
                        hintText: 'e.g. A snack or extra fruit outside the plan...',
                        filled: true,
                        fillColor: const Color(0xFFF1F3F4),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
                        suffixIcon: IconButton(icon: const Icon(Icons.send, color: Color(0xFF1A73E8)), onPressed: _submitTextLog),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 24),
            const Align(
              alignment: Alignment.centerLeft,
              child: Text('Tracker & Logs', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            ),
            const SizedBox(height: 12),
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE8ECEF), width: 1),
              ),
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.restaurant_menu, color: Color(0xFF1A73E8)),
                    title: const Text('Track Your Dish', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                    subtitle: const Text('Scan plate to guess weight, portion, and nutrients', style: TextStyle(fontSize: 11)),
                    trailing: const Icon(Icons.chevron_right, color: Colors.grey),
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => ScanNutrientsScreen(
                            plannedMeals: widget.plannedMeals,
                            onMealLogged: widget.onMealLogged,
                          ),
                        ),
                      );
                    },
                  ),
                  const Divider(height: 1, indent: 56, endIndent: 16),
                  ListTile(
                    leading: const Icon(Icons.history, color: Color(0xFF1A73E8)),
                    title: const Text('Timeline Logs', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                    subtitle: const Text('View daily logs history and acceptance status', style: TextStyle(fontSize: 11)),
                    trailing: const Icon(Icons.chevron_right, color: Colors.grey),
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => GoogleTimelineScreen(
                            mealLogsStream: widget.mealLogsStream,
                            onMealLogRemoved: widget.onMealLogRemoved,
                          ),
                        ),
                      );
                    },
                  ),
                  const Divider(height: 1, indent: 56, endIndent: 16),
                  ListTile(
                    leading: const Icon(Icons.local_drink_rounded, color: Color(0xFF1A73E8)),
                    title: const Text('Water & Hydration', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                    subtitle: const Text('Hydration guidelines and animated daily logging', style: TextStyle(fontSize: 11)),
                    trailing: const Icon(Icons.chevron_right, color: Colors.grey),
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => GoogleHydrationScreen(
                            baby: widget.baby,
                            babyRef: widget.babyRef,
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAlertCard(String text, Color bg, Color textC) {
    return Container(
      padding: const EdgeInsets.all(16),
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20), border: Border.all(color: textC.withValues(alpha: 0.1))),
      child: Row(
        children: [
          Icon(Icons.security, color: textC),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: TextStyle(color: textC, fontWeight: FontWeight.bold, fontSize: 13))),
        ],
      ),
    );
  }

}

// ------------------------------------
// PLANNER SCREEN
// ------------------------------------
class GooglePlannerScreen extends StatefulWidget {
  final BabyProfile baby;
  final List<SymptomLog> symptomLogs;
  final List<MealLog> mealLogs;
  final Stream<List<MealLog>> mealLogsStream;
  final DocumentReference babyRef;
  final List<PlannedMeal> plannedMeals;
  final Stream<List<PlannedMeal>> plannedMealsStream;
  final Function(int, PlannedMeal) onMealReplaced;
  final Function(int, double) onMealCompleted;
  final int babyAgeMonths;

  const GooglePlannerScreen({
    super.key,
    required this.baby,
    required this.symptomLogs,
    required this.mealLogs,
    required this.mealLogsStream,
    required this.babyRef,
    required this.plannedMeals,
    required this.plannedMealsStream,
    required this.onMealReplaced,
    required this.onMealCompleted,
    required this.babyAgeMonths,
  });

  @override
  State<GooglePlannerScreen> createState() => _GooglePlannerScreenState();
}

class _GooglePlannerScreenState extends State<GooglePlannerScreen> {
  bool _adapting = false;
  String _loadingMessage = 'Adapting meal plan...';
  Map<String, bool> _manualChecklist = {};

  @override
  void initState() {
    super.initState();
    _loadManualChecklist();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _autoRefreshIfNeeded();
    });
  }

  @override
  void didUpdateWidget(covariant GooglePlannerScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    _autoRefreshIfNeeded();
  }

  void _autoRefreshIfNeeded() {
    double currentSum = 0;
    for (var meal in widget.plannedMeals) {
      currentSum += meal.nutrients['calories'] ?? 0.0;
    }
    final isOldStaticPlan = currentSum > 0 && (currentSum - 375.0).abs() < 1.0;
    if (widget.plannedMeals.isEmpty || isOldStaticPlan) {
      _generateAIPlan(silent: true);
    }
  }

  void _loadManualChecklist() async {
    try {
      final snap = await widget.babyRef.collection('daily_checklist').doc('today').get();
      if (snap.exists && snap.data() != null) {
        if (mounted) {
          setState(() {
            _manualChecklist = Map<String, bool>.from(snap.data()!);
          });
        }
      }
    } catch (_) {}
  }

  void _toggleChecklist(String ing, bool val) async {
    setState(() {
      _manualChecklist[ing] = val;
    });
    try {
      await widget.babyRef.collection('daily_checklist').doc('today').set(_manualChecklist);
    } catch (_) {}
  }



  String get _countryCode {
    try {
      final name = Platform.localeName;
      if (name.contains('_')) {
        return name.split('_').last.toUpperCase();
      }
      return name.toUpperCase();
    } catch (_) {
      return 'US';
    }
  }

  // Calculate dynamic targets
  double get _bmi {
    if (widget.baby.currentHeightCm <= 0) return 0.0;
    final heightM = widget.baby.currentHeightCm / 100.0;
    return widget.baby.currentWeightKg / (heightM * heightM);
  }

  String get _bmiStatus {
    final val = _bmi;
    if (val <= 0) return 'Unknown';
    if (val < 13.5) return 'Low Weight';
    if (val > 18.0) return 'High Weight';
    return 'Healthy Weight';
  }

  double get _targetCalories {
    final age = widget.babyAgeMonths;
    double base = 1000.0; // Standard toddler baseline (12-36m)
    if (age < 6) {
      base = 550.0;
    } else if (age <= 12) {
      base = 800.0;
    }
    if (widget.baby.currentWeightKg > 2.5) {
      double weightBase = widget.baby.currentWeightKg * 95;
      if (_bmiStatus == 'Low Weight') weightBase *= 1.1;
      if (_bmiStatus == 'High Weight') weightBase *= 0.95;
      base = (base + weightBase) / 2;
    }
    return base;
  }

  double get _targetProtein {
    final age = widget.babyAgeMonths;
    if (age < 6) return 9.0;
    if (age <= 12) return 11.0;
    return 13.0;
  }

  double get _targetCarbs {
    final age = widget.babyAgeMonths;
    if (age < 6) return 60.0;
    if (age <= 12) return 95.0;
    return 130.0;
  }

  double get _targetFat {
    final age = widget.babyAgeMonths;
    if (age < 6) return 30.0;
    if (age <= 12) return 30.0;
    return 35.0;
  }

  double get _targetIron {
    final age = widget.babyAgeMonths;
    if (age < 6) return 0.27;
    if (age <= 12) return 11.0;
    return 7.0;
  }

  String get _feedingFrequency {
    final age = widget.babyAgeMonths;
    if (age < 6) return "Breastmilk/Formula on demand (approx. 6-8 feeds/day)";
    if (age <= 8) return "2 Solid meals + breastmilk/formula (approx. 4-6 feeds/day)";
    if (age <= 11) return "3 Solid meals + breastmilk/formula (approx. 4-5 feeds/day)";
    return "3 Solid meals + 2 healthy snacks (approx. 4-5 feeds/day)";
  }

  Future<void> _generateAIPlan({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _adapting = true;
        _loadingMessage = 'AI is curating age-appropriate recipes avoiding allergens...';
      });
    }

    try {
      // Clear today's logged meals from meals collection so they are erased from weekly logs on refresh
      final todayStr = DateTime.now().toIso8601String().substring(0, 10);
      final mealsSnap = await widget.babyRef.collection('meals').get();
      for (var doc in mealsSnap.docs) {
        final dateTimeStr = doc.data()['dateTime'] as String?;
        if (dateTimeStr != null && dateTimeStr.startsWith(todayStr)) {
          await doc.reference.delete();
        }
      }

      final avoidFoods = widget.symptomLogs
          .where((log) => log.type.startsWith('Avoid Food: '))
          .map((log) => log.type.replaceFirst('Avoid Food: ', '').trim().toLowerCase())
          .toList();

      final symptoms = widget.symptomLogs
          .where((log) => !log.type.startsWith('Avoid Food: '))
          .map((log) => log.type)
          .toList();

      final newMeals = await AIService.generatePlan(
        weightKg: widget.baby.currentWeightKg,
        heightCm: widget.baby.currentHeightCm,
        ageMonths: widget.babyAgeMonths,
        symptoms: symptoms,
        allergies: avoidFoods,
        countryCode: _countryCode,
        targetCalories: _targetCalories,
        targetProtein: _targetProtein,
        targetCarbs: _targetCarbs,
        targetFat: _targetFat,
        targetIron: _targetIron,
      );

      for (int i = 0; i < newMeals.length; i++) {
        final mealId = 'p${i + 1}';
        final meal = newMeals[i].copyWith(isCompleted: false, isRefused: false);
        await widget.babyRef.collection('planned_meals').doc(mealId).set({
          'title': meal.title,
          'timeOfDay': meal.timeOfDay,
          'ingredients': meal.ingredients,
          'texture': meal.texture,
          'nutrients': meal.nutrients,
          'isCompleted': false,
          'isRefused': false,
          'suggestionReason': meal.suggestionReason,
        });
      }

      if (!silent && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Daily plan regenerated successfully!'), backgroundColor: Color(0xFF1E8E3E)),
        );
      }
    } catch (e) {
      if (!silent && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error generating plan: $e'), backgroundColor: const Color(0xFFD93025)),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _adapting = false);
      }
    }
  }

  void _markEatenDirectly(int index) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      backgroundColor: Colors.white,
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'How much did baby eat?',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: Colors.black87),
                ),
                const SizedBox(height: 8),
                Text(
                  'Choose the portion to calculate consumed nutrients.',
                  style: TextStyle(color: Colors.grey[600], fontSize: 13),
                ),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _buildPortionOption(index, 0.10, '10%'),
                    _buildPortionOption(index, 0.25, '25%'),
                    _buildPortionOption(index, 0.50, '50%'),
                    _buildPortionOption(index, 0.75, '75%'),
                    _buildPortionOption(index, 1.00, '100%'),
                  ],
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildPortionOption(int index, double portion, String label) {
    return ElevatedButton(
      style: ElevatedButton.styleFrom(
        backgroundColor: const Color(0xFF1E8E3E),
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        elevation: 0,
      ),
      onPressed: () {
        Navigator.pop(context);
        widget.onMealCompleted(index, portion);
      },
      child: Text(label, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
    );
  }

  void _markRefusedDirectly(int index) async {
    final meal = widget.plannedMeals[index];
    if (meal.isCompleted || meal.isRefused) return;
    await widget.babyRef.collection('planned_meals').doc(meal.id).update({
      'isRefused': true,
      'isCompleted': true,
    });
    await widget.babyRef.collection('meals').add({
      'title': meal.title,
      'dateTime': DateTime.now().toIso8601String(),
      'ingredients': meal.ingredients,
      'texture': meal.texture,
      'acceptance': 'Refused',
      'nutrients': meal.nutrients,
      'refusalNotes': 'Skipped / Didn\'t eat',
    });
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Meal marked: Didn\'t Eat.')),
      );
    }
  }

  void _triggerAdjustmentDialog(int index) {
    final controller = TextEditingController();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom + 24, left: 24, right: 24, top: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Change Meal with AI', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
            const SizedBox(height: 8),
            Text('Tell the AI what ingredients you don\'t have or how to alter the texture.', style: TextStyle(color: Colors.grey[600], fontSize: 13)),
            const SizedBox(height: 16),
            TextField(
              controller: controller,
              decoration: InputDecoration(
                hintText: 'e.g. Swap apple with pear and make it a soft mash',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
              maxLines: null,
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF1A73E8),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () {
                  final text = controller.text.trim();
                  Navigator.pop(context);
                  if (text.isNotEmpty) {
                    _adjustMeal(index, text);
                  }
                },
                child: const Text('Adjust Meal Plan', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _adjustMeal(int index, String request) async {
    setState(() {
      _adapting = true;
      _loadingMessage = 'Replacing meal via AI...';
    });
    try {
      final adjusted = await AIService.adjustPlannedMeal(
        currentMeal: widget.plannedMeals[index],
        request: request,
        babyAgeMonths: widget.babyAgeMonths,
        countryCode: _countryCode,
      );
      widget.onMealReplaced(index, adjusted);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to adjust meal: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _adapting = false);
      }
    }
  }

  void _showRecipeDetail(PlannedMeal meal) async {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => DraggableScrollableSheet(
        initialChildSize: 0.7,
        maxChildSize: 0.9,
        builder: (context, scrollController) => Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: const EdgeInsets.all(24),
          child: FutureBuilder<List<String>>(
            future: AIService.generateRecipeSteps(meal.title, meal.ingredients),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              final steps = snapshot.data ?? [];
              return ListView(
                controller: scrollController,
                children: [
                  Text(meal.title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 20)),
                  const SizedBox(height: 6),
                  Text('Texture: ${meal.texture}', style: TextStyle(color: Colors.grey[600], fontSize: 13, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 16),
                  const Text('Ingredients Required:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: meal.ingredients.map((ing) => Chip(label: Text(ing))).toList(),
                  ),
                  const SizedBox(height: 20),
                  const Text('AI Preparation Steps:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                  const SizedBox(height: 10),
                  ...steps.asMap().entries.map((entry) {
                    final idx = entry.key + 1;
                    final text = entry.value;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12.0),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          CircleAvatar(
                            radius: 12,
                            backgroundColor: const Color(0xFFE8F0FE),
                            child: Text('$idx', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF1A73E8))),
                          ),
                          const SizedBox(width: 12),
                          Expanded(child: Text(text, style: const TextStyle(fontSize: 14))),
                        ],
                      ),
                    );
                  }),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  void _openAppleDetailsSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => DraggableScrollableSheet(
        initialChildSize: 0.95,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        builder: (context, scrollController) => StreamBuilder<List<MealLog>>(
          stream: widget.mealLogsStream,
          builder: (context, mealLogsSnap) {
            final liveMealLogs = mealLogsSnap.data ?? widget.mealLogs;
            return StreamBuilder<List<PlannedMeal>>(
              stream: widget.plannedMealsStream,
              builder: (context, plannedMealsSnap) {
                final livePlannedMeals = plannedMealsSnap.data ?? widget.plannedMeals;

                double consumedCalories = 0;
                double consumedProtein = 0;
                double consumedCarbs = 0;
                double consumedFat = 0;
                double consumedIron = 0;

                // Calculate total targets as the sum of all planned meals of today
                double targetCalories = 0;
                double targetProtein = 0;
                double targetCarbs = 0;
                double targetFat = 0;
                double targetIron = 0;

                for (var meal in livePlannedMeals) {
                  // Add up planned targets
                  targetCalories += meal.nutrients['calories'] ?? 0.0;
                  targetProtein += meal.nutrients['protein'] ?? 0.0;
                  targetCarbs += meal.nutrients['carbs'] ?? 0.0;
                  targetFat += meal.nutrients['fat'] ?? 0.0;
                  targetIron += meal.nutrients['iron'] ?? 0.0;
                }

                final today = DateTime.now();
                for (var log in liveMealLogs) {
                  if (log.dateTime.year == today.year &&
                      log.dateTime.month == today.month &&
                      log.dateTime.day == today.day &&
                      log.acceptance != 'Refused') {
                    consumedCalories += log.nutrients['calories'] ?? 0.0;
                    consumedProtein += log.nutrients['protein'] ?? 0.0;
                    consumedCarbs += log.nutrients['carbs'] ?? 0.0;
                    consumedFat += log.nutrients['fat'] ?? 0.0;
                    consumedIron += log.nutrients['iron'] ?? 0.0;
                  }
                }

                // Fallback to age RDA baselines if planner is empty
                if (targetCalories <= 0) targetCalories = _targetCalories;
                if (targetProtein <= 0) targetProtein = _targetProtein;
                if (targetCarbs <= 0) targetCarbs = _targetCarbs;
                if (targetFat <= 0) targetFat = _targetFat;
                if (targetIron <= 0) targetIron = _targetIron;

                // Aggregate unique ingredients for today's meals
                final Set<String> uniqueIngredients = {};
                for (var meal in livePlannedMeals) {
                  for (var ing in meal.ingredients) {
                    if (ing.trim().isNotEmpty) uniqueIngredients.add(ing.trim());
                  }
                }

                // Weekly reports math
                final Map<String, double> weeklyCalories = {};
                for (int i = 0; i < 7; i++) {
                  final d = today.subtract(Duration(days: i));
                  final key = "${d.month}/${d.day}";
                  weeklyCalories[key] = 0;
                  for (var log in liveMealLogs) {
                    if (log.dateTime.year == d.year &&
                        log.dateTime.month == d.month &&
                        log.dateTime.day == d.day &&
                        log.acceptance != 'Refused') {
                      weeklyCalories[key] = (weeklyCalories[key] ?? 0.0) + (log.nutrients['calories'] ?? 0.0);
                    }
                  }
                }
                final sortedKeys = weeklyCalories.keys.toList().reversed.toList();

                bool isIngredientEatenLive(String ing) {
                  final normalized = ing.trim().toLowerCase();
                  for (var meal in livePlannedMeals) {
                    if (meal.isCompleted && !meal.isRefused) {
                      if (meal.ingredients.any((i) => i.trim().toLowerCase() == normalized)) {
                        return true;
                      }
                    }
                  }
                  return _manualChecklist[ing] ?? false;
                }

                return StatefulBuilder(
                  builder: (context, setModalState) {
                    return Container(
                      decoration: const BoxDecoration(
                        color: Color(0xFFF8F9FA),
                        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                      ),
                      child: DefaultTabController(
                        length: 3,
                        child: Column(
                          children: [
                            const SizedBox(height: 10),
                            Container(
                              height: 5,
                              width: 40,
                              decoration: BoxDecoration(color: Colors.grey[300], borderRadius: BorderRadius.circular(10)),
                            ),
                            const SizedBox(height: 10),
                            const TabBar(
                              tabs: [
                                Tab(text: "Growth & Progress"),
                                Tab(text: "Weekly Logs"),
                                Tab(text: "Food Checklist"),
                              ],
                              labelColor: Color(0xFF1A73E8),
                              unselectedLabelColor: Colors.grey,
                              indicatorColor: Color(0xFF1A73E8),
                            ),
                            Expanded(
                              child: TabBarView(
                                children: [
                                  // Tab 1: Child Details & Nutrients Tracking
                                  ListView(
                                    controller: scrollController,
                                    padding: const EdgeInsets.all(20),
                                    children: [
                                      Card(
                                        elevation: 0,
                                        color: Colors.white,
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: Colors.grey[200]!)),
                                        child: Padding(
                                          padding: const EdgeInsets.all(18),
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              const Text("Baby Profile Details", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                                              const SizedBox(height: 12),
                                              _buildProfileRow("Name", widget.baby.name),
                                              _buildProfileRow("Age", "${widget.babyAgeMonths} Months"),
                                              _buildProfileRow("Weight", "${widget.baby.currentWeightKg} kg"),
                                              _buildProfileRow("Height", "${widget.baby.currentHeightCm} cm"),
                                              _buildProfileRow("BMI", "${_bmi.toStringAsFixed(1)} ($_bmiStatus)"),
                                              _buildProfileRow("Frequencies", _feedingFrequency),
                                            ],
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 18),
                                      Card(
                                        elevation: 0,
                                        color: Colors.white,
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: Colors.grey[200]!)),
                                        child: Padding(
                                          padding: const EdgeInsets.all(18),
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              const Text("Today's Consumed Nutrients", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                                              const SizedBox(height: 16),
                                              _buildTrackingBar("Calories", consumedCalories, targetCalories, "kcal", Colors.blue),
                                              const SizedBox(height: 12),
                                              _buildTrackingBar("Protein", consumedProtein, targetProtein, "g", Colors.green),
                                              const SizedBox(height: 12),
                                              _buildTrackingBar("Carbs", consumedCarbs, targetCarbs, "g", Colors.purple),
                                              const SizedBox(height: 12),
                                              _buildTrackingBar("Fat", consumedFat, targetFat, "g", Colors.teal),
                                              const SizedBox(height: 12),
                                              _buildTrackingBar("Iron", consumedIron, targetIron, "mg", Colors.orange),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),

                                  // Tab 2: Weekly Reports
                                  ListView(
                                    controller: scrollController,
                                    padding: const EdgeInsets.all(20),
                                    children: [
                                      Card(
                                        elevation: 0,
                                        color: Colors.white,
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: Colors.grey[200]!)),
                                        child: Padding(
                                          padding: const EdgeInsets.all(18),
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              const Text("Weekly Calorie Consumption", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                                              const SizedBox(height: 16),
                                              ...sortedKeys.map((key) {
                                                final cal = weeklyCalories[key] ?? 0.0;
                                                return Padding(
                                                  padding: const EdgeInsets.only(bottom: 12.0),
                                                  child: Row(
                                                    children: [
                                                      SizedBox(width: 45, child: Text(key, style: const TextStyle(fontWeight: FontWeight.w600))),
                                                      Expanded(
                                                        child: LinearProgressIndicator(
                                                          value: (cal / _targetCalories).clamp(0.0, 1.0),
                                                          minHeight: 12,
                                                          borderRadius: BorderRadius.circular(6),
                                                          backgroundColor: Colors.grey[200],
                                                          valueColor: const AlwaysStoppedAnimation<Color>(Colors.green),
                                                        ),
                                                      ),
                                                      const SizedBox(width: 10),
                                                      Text("${cal.round()} kcal"),
                                                    ],
                                                  ),
                                                );
                                              }),
                                            ],
                                          ),
                                        ),
                                      )
                                    ],
                                  ),

                                  // Tab 3: Food Checklist
                                  ListView(
                                    controller: scrollController,
                                    padding: const EdgeInsets.all(20),
                                    children: [
                                      Card(
                                        elevation: 0,
                                        color: Colors.white,
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: Colors.grey[200]!)),
                                        child: Padding(
                                          padding: const EdgeInsets.all(18),
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              const Text("Today's Food Checklist", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                                              const SizedBox(height: 4),
                                              const Text("Mark foods baby consumed or let them automatically check off as baby eats.", style: TextStyle(color: Colors.grey, fontSize: 12)),
                                              const SizedBox(height: 16),
                                              if (uniqueIngredients.isEmpty)
                                                const Center(child: Text("No items today. Generate a plan first.", style: TextStyle(color: Colors.grey)))
                                              else
                                                ...uniqueIngredients.map((ing) {
                                                  final eaten = isIngredientEatenLive(ing);
                                                  return CheckboxListTile(
                                                    title: Text(ing, style: TextStyle(fontWeight: FontWeight.w600, decoration: eaten ? TextDecoration.lineThrough : null)),
                                                    value: eaten,
                                                    activeColor: const Color(0xFF1E8E3E),
                                                    onChanged: (val) {
                                                      if (val != null) {
                                                        _toggleChecklist(ing, val);
                                                        setModalState(() {});
                                                      }
                                                    },
                                                  );
                                                }),
                                            ],
                                          ),
                                        ),
                                      )
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            );
          },
        ),
      ),
    );
  }

  Widget _buildProfileRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(color: Colors.grey, fontWeight: FontWeight.w500)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTrackingBar(String label, double current, double target, String unit, Color color) {
    final ratio = (current / target).clamp(0.0, 1.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
            Text("${current.round()}/${target.round()} $unit (${(ratio * 100).toInt()}%)", style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 12)),
          ],
        ),
        const SizedBox(height: 6),
        LinearProgressIndicator(
          value: ratio,
          minHeight: 8,
          borderRadius: BorderRadius.circular(4),
          backgroundColor: Colors.grey[200],
          valueColor: AlwaysStoppedAnimation<Color>(color),
        ),
      ],
    );
  }

  Widget _buildRdaTargetsCard() {
    return Card(
      color: Colors.white,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 20),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: const Color(0xFFE8F0FE), width: 1.5),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.analytics, color: Color(0xFF1A73E8), size: 22),
                const SizedBox(width: 8),
                const Text(
                  'Daily Pediatric Targets (RDA)',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.black87),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              "Minimum nutritional amounts required per day for your child's age (${widget.babyAgeMonths}m), weight (${widget.baby.currentWeightKg}kg), and BMI status ($_bmiStatus). The AI meal plan below is generated to fulfill these requirements.",
              style: TextStyle(color: Colors.grey[600], fontSize: 12.5, height: 1.4),
            ),
            const SizedBox(height: 16),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _buildRdaMiniBox('Calories', '${_targetCalories.round()} kcal', const Color(0xFFE8F0FE), const Color(0xFF1A73E8)),
                  _buildRdaMiniBox('Protein', '${_targetProtein.toStringAsFixed(1)}g', const Color(0xFFE6F4EA), const Color(0xFF1E8E3E)),
                  _buildRdaMiniBox('Carbs', '${_targetCarbs.toStringAsFixed(1)}g', const Color(0xFFF3E8FF), const Color(0xFF9333EA)),
                  _buildRdaMiniBox('Fat', '${_targetFat.toStringAsFixed(1)}g', const Color(0xFFE6FFFA), const Color(0xFF0D9488)),
                  _buildRdaMiniBox('Iron', '${_targetIron.toStringAsFixed(1)}mg', const Color(0xFFFEF3C7), const Color(0xFFD97706)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRdaMiniBox(String label, String value, Color bgColor, Color textColor) {
    return Container(
      margin: const EdgeInsets.only(right: 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: textColor.withValues(alpha: 0.8))),
          const SizedBox(height: 2),
          Text(value, style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: textColor)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: const Text('Feeding Schedule', style: TextStyle(fontWeight: FontWeight.w800, color: Colors.black, fontSize: 20)),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: Color(0xFF1E8E3E)),
            onPressed: () => _generateAIPlan(),
            tooltip: 'Regenerate plan',
          ),
          IconButton(
            icon: const Icon(Icons.info_outline, color: Color(0xFF1A73E8)),
            onPressed: _openAppleDetailsSheet,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Stack(
        children: [
          ListView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
            children: [
              _buildRdaTargetsCard(),
              if (widget.plannedMeals.isEmpty)
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
                  child: const Center(
                    child: Text('No meals planned. Click refresh above to create an AI-powered feed schedule.', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey)),
                  ),
                )
              else
                ...widget.plannedMeals.asMap().entries.map((entry) {
                  final index = entry.key;
                  final meal = entry.value;
                  return _buildMealCard(index, meal);
                }),
            ],
          ),
          if (_adapting)
            Container(
              color: Colors.black.withValues(alpha: 0.5),
              child: Center(
                child: Card(
                  margin: const EdgeInsets.all(32),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const CircularProgressIndicator(),
                        const SizedBox(height: 16),
                        Text(_loadingMessage, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildMealCard(int index, PlannedMeal meal) {
    return Card(
      color: Colors.white,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: Colors.grey[100]!, width: 1.5),
      ),
      child: InkWell(
        onTap: () => _showRecipeDetail(meal),
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(color: const Color(0xFFE8F0FE), borderRadius: BorderRadius.circular(10)),
                    child: Text(meal.timeOfDay.toUpperCase(), style: const TextStyle(color: Color(0xFF1A73E8), fontWeight: FontWeight.bold, fontSize: 10)),
                  ),
                  if (meal.isCompleted)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(color: const Color(0xFFE6F4EA), borderRadius: BorderRadius.circular(8)),
                      child: Row(
                        children: [
                          Icon(meal.isRefused ? Icons.sentiment_very_dissatisfied : Icons.check_circle, color: meal.isRefused ? const Color(0xFFD93025) : const Color(0xFF1E8E3E), size: 14),
                          const SizedBox(width: 4),
                          Text(
                            meal.isRefused ? 'Refused' : 'Eaten (${(meal.portionEaten * 100).toInt()}%)',
                            style: TextStyle(color: meal.isRefused ? const Color(0xFFD93025) : const Color(0xFF1E8E3E), fontWeight: FontWeight.bold, fontSize: 11),
                          ),
                        ],
                      ),
                    )
                  else if (meal.isRefused)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(color: const Color(0xFFFCE8E6), borderRadius: BorderRadius.circular(8)),
                      child: const Row(
                        children: [
                          Icon(Icons.cancel, color: Color(0xFFD93025), size: 14),
                          const SizedBox(width: 4),
                          Text('Skipped / Refused', style: TextStyle(color: Color(0xFFD93025), fontWeight: FontWeight.bold, fontSize: 11)),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Text(meal.title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.black87)),
              const SizedBox(height: 4),
              Text('${meal.texture} • Ingredients: ${meal.ingredients.join(', ')}', style: TextStyle(color: Colors.grey[600], fontSize: 13)),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(color: const Color(0xFFF8F9FA), borderRadius: BorderRadius.circular(10)),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Cal: ${meal.nutrients['calories']?.round() ?? 0}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                    Text('Prot: ${meal.nutrients['protein']?.toStringAsFixed(1) ?? '0'}g', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                    Text('Carbs: ${meal.nutrients['carbs']?.toStringAsFixed(1) ?? '0'}g', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                    Text('Fat: ${meal.nutrients['fat']?.toStringAsFixed(1) ?? '0'}g', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                    Text('Iron: ${meal.nutrients['iron']?.toStringAsFixed(1) ?? '0'}mg', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
              if (meal.suggestionReason != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(12),
                  width: double.infinity,
                  decoration: BoxDecoration(color: const Color(0xFFF1F3F4), borderRadius: BorderRadius.circular(12)),
                  child: Text(meal.suggestionReason!, style: const TextStyle(fontSize: 12, fontStyle: FontStyle.italic, color: Colors.black54)),
                ),
              ],
              if (!meal.isCompleted && !meal.isRefused) ...[
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)), padding: const EdgeInsets.symmetric(vertical: 10)),
                        onPressed: () => _triggerAdjustmentDialog(index),
                        child: const Text('Change w/ AI', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)), padding: const EdgeInsets.symmetric(vertical: 10), foregroundColor: const Color(0xFFD93025)),
                        onPressed: () => _markRefusedDirectly(index),
                        child: const Text('Didn\'t Eat', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1A73E8), foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)), padding: const EdgeInsets.symmetric(vertical: 10), elevation: 0),
                        onPressed: () => _markEatenDirectly(index),
                        child: const Text('Mark Eaten', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ------------------------------------
// RECIPE LAB
// ------------------------------------
class GoogleRecipeScreen extends StatefulWidget {
  final int babyAgeMonths;

  const GoogleRecipeScreen({super.key, required this.babyAgeMonths});

  @override
  State<GoogleRecipeScreen> createState() => _GoogleRecipeScreenState();
}

class _GoogleRecipeScreenState extends State<GoogleRecipeScreen> {
  final List<String> _ingredientDatabase = [
    'Apple', 'Banana', 'Carrot', 'Pear', 'Sweet Potato', 'Formula', 'Breastmilk',
    'Avocado', 'Broccoli', 'Spinach', 'Pumpkin', 'Butternut Squash', 'Zucchini',
    'Peas', 'Green Beans', 'Potato', 'Cauliflower', 'Oats', 'Rice', 'Quinoa',
    'Barley', 'Chicken', 'Turkey', 'Beef', 'Salmon', 'Cod', 'Lentils', 'Chickpeas',
    'Yogurt', 'Cheese', 'Egg', 'Tofu', 'Blueberries', 'Strawberries', 'Mango',
    'Peach', 'Plum', 'Prune', 'Apricot', 'Papaya', 'Kiwi', 'Melon', 'Cantaloupe',
    'Raspberries', 'Blackberries', 'Coconut Milk', 'Olive Oil', 'Ghee', 'Butter',
    'Cinnamon', 'Nutmeg', 'Mint', 'Coriander', 'Parsley'
  ];

  final List<String> _selected = [];
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _adjustmentController = TextEditingController();
  String _searchQuery = "";
  late String _texture;
  Recipe? _generated;
  bool _loading = false;
  bool _adjusting = false;
  int _currentStepIndex = 0;
  int _currentWizardStep = 0;

  List<String> _getAgeAppropriateTextures() {
    final age = widget.babyAgeMonths;
    if (age < 6) {
      return ['Smooth Puree', 'Thin Puree'];
    } else if (age >= 6 && age < 8) {
      return ['Smooth Puree', 'Thin Puree', 'Thick Puree', 'Smooth Mash'];
    } else if (age >= 8 && age < 10) {
      return ['Thick Puree', 'Chunky Mash', 'Soft Finger Foods', 'Smooth Puree'];
    } else if (age >= 10 && age < 12) {
      return ['Chunky Mash', 'BLW (Finger Foods)', 'Soft Solids', 'Thick Puree'];
    } else {
      return ['BLW (Finger Foods)', 'Soft Solids', 'Family Table Food', 'Chunky Mash'];
    }
  }

  @override
  void initState() {
    super.initState();
    _texture = _getAgeAppropriateTextures().first;
    _searchController.addListener(() {
      setState(() {
        _searchQuery = _searchController.text.trim();
      });
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _adjustmentController.dispose();
    super.dispose();
  }

  void _sendRecipeChatMessage() async {
    final text = _adjustmentController.text.trim();
    if (text.isEmpty) return;
    
    setState(() => _adjusting = true);
    try {
      Recipe updated;
      if (_generated != null) {
        updated = await AIService.adjustRecipe(
          currentRecipe: _generated!,
          adjustmentInstructions: text,
          babyAgeMonths: widget.babyAgeMonths,
        );
      } else {
        setState(() => _loading = true);
        updated = await AIService.generateRecipeFromText(
          promptText: text,
          targetTexture: _texture,
          babyAgeMonths: widget.babyAgeMonths,
        );
      }
      setState(() {
        _generated = updated;
        _currentStepIndex = 0;
      });
      _adjustmentController.clear();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to process request: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _adjusting = false;
          _loading = false;
        });
      }
    }
  }

  void _generate() async {
    if (_selected.isEmpty) return;
    setState(() {
      _loading = true;
      _currentWizardStep = 2;
    });
    final rec = await AIService.generateRecipe(
      availableIngredients: _selected,
      targetTexture: _texture,
      babyAgeMonths: widget.babyAgeMonths,
    );
    setState(() {
      _generated = rec;
      _currentStepIndex = 0;
      _loading = false;
    });
  }

  Widget _buildWizardProgress() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE5E5EA), width: 0.5),
      ),
      child: Row(
        children: [
          _buildStepIndicator(0, 'Pantry'),
          _buildStepLine(0),
          _buildStepIndicator(1, 'Preference'),
          _buildStepLine(1),
          _buildStepIndicator(2, 'Recipe'),
        ],
      ),
    );
  }

  Widget _buildStepIndicator(int stepIndex, String title) {
    final isActive = _currentWizardStep == stepIndex;
    final isCompleted = _currentWizardStep > stepIndex;
    
    return Expanded(
      child: Column(
        children: [
          CircleAvatar(
            radius: 14,
            backgroundColor: isActive 
                ? const Color(0xFF007AFF) 
                : (isCompleted ? const Color(0xFF34C759) : Colors.grey[300]),
            child: isCompleted
                ? const Icon(Icons.check, size: 16, color: Colors.white)
                : Text(
                    '${stepIndex + 1}',
                    style: TextStyle(
                      color: isActive || isCompleted ? Colors.white : Colors.grey[600],
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
          ),
          const SizedBox(height: 4),
          Text(
            title,
            style: TextStyle(
              fontSize: 11,
              fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
              color: isActive ? const Color(0xFF007AFF) : Colors.grey[600],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStepLine(int stepIndex) {
    final isCompleted = _currentWizardStep > stepIndex;
    return Container(
      width: 24,
      height: 2,
      color: isCompleted ? const Color(0xFF34C759) : Colors.grey[300],
    );
  }

  @override
  Widget build(BuildContext context) {
    final ageText = "${widget.babyAgeMonths}m";
    final appropriateTextures = _getAgeAppropriateTextures();
    
    final searchResults = _searchQuery.isEmpty
        ? <String>[]
        : _ingredientDatabase
            .where((item) => item.toLowerCase().contains(_searchQuery.toLowerCase()))
            .toList();

    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      appBar: AppBar(
        title: const Text(
          'AI Recipes',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 28, color: Colors.black, letterSpacing: -0.5),
        ),
        backgroundColor: const Color(0xFFF2F2F7),
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: const Color(0xFFE8F0FE).withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFF007AFF).withValues(alpha: 0.1)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.child_care, color: Color(0xFF007AFF)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      "Showing preferences for baby aged $ageText. AI will adapt consistency accordingly.",
                      style: const TextStyle(color: Color(0xFF0056B3), fontWeight: FontWeight.w500, fontSize: 13),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            _buildWizardProgress(),
            const SizedBox(height: 16),

            if (_currentWizardStep == 0) ...[
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.04),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Step 1: Search & Add Ingredients',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18, color: Colors.black, letterSpacing: -0.3),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Select the ingredients you currently have in your pantry.',
                      style: TextStyle(color: Colors.grey[600], fontSize: 13),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _searchController,
                      decoration: InputDecoration(
                        hintText: 'Search e.g. Apple, Carrot, Ghee...',
                        hintStyle: TextStyle(color: Colors.grey[500], fontSize: 14),
                        prefixIcon: const Icon(Icons.search, color: Colors.grey, size: 20),
                        suffixIcon: _searchQuery.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear, size: 18),
                                onPressed: () => _searchController.clear(),
                              )
                            : null,
                        filled: true,
                        fillColor: const Color(0xFFF2F2F7),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                        contentPadding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                      ),
                    ),
                    
                    if (searchResults.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Container(
                        constraints: const BoxConstraints(maxHeight: 200),
                        decoration: BoxDecoration(
                          border: Border.all(color: Colors.grey[200]!),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: ListView.builder(
                            shrinkWrap: true,
                            itemCount: searchResults.length,
                            itemBuilder: (context, index) {
                              final item = searchResults[index];
                              final isSelected = _selected.contains(item);
                              return CheckboxListTile(
                                title: Text(item, style: const TextStyle(fontSize: 15)),
                                value: isSelected,
                                activeColor: const Color(0xFF007AFF),
                                onChanged: (val) {
                                  setState(() {
                                    if (val == true) {
                                      if (!_selected.contains(item)) _selected.add(item);
                                    } else {
                                      _selected.remove(item);
                                    }
                                  });
                                },
                              );
                            },
                          ),
                        ),
                      ),
                    ] else if (_searchQuery.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      ListTile(
                        title: Text("Add custom item: '$_searchQuery'", style: const TextStyle(fontSize: 15)),
                        trailing: const Icon(Icons.add, color: Color(0xFF007AFF)),
                        onTap: () {
                          setState(() {
                            if (!_selected.contains(_searchQuery)) {
                              _selected.add(_searchQuery);
                            }
                            _searchController.clear();
                          });
                        },
                      ),
                    ],
                    
                    const SizedBox(height: 24),

                    const Text(
                      'Pantry Inventory Selected',
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: Colors.black),
                    ),
                    const SizedBox(height: 8),
                    if (_selected.isEmpty)
                      Text(
                        'No ingredients selected yet. Search above to add items to your pantry.',
                        style: TextStyle(color: Colors.grey[500], fontSize: 13, fontStyle: FontStyle.italic),
                      )
                    else
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: _selected.map((ing) {
                          return Chip(
                            label: Text(ing, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
                            backgroundColor: const Color(0xFFF2F2F7),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(100), side: BorderSide.none),
                            deleteIcon: const Icon(Icons.close, size: 14, color: Colors.grey),
                            onDeleted: () {
                              setState(() {
                                _selected.remove(ing);
                              });
                            },
                          );
                        }).toList(),
                      ),
                    
                    const SizedBox(height: 28),

                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF007AFF),
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        onPressed: _selected.isEmpty
                            ? null
                            : () => setState(() => _currentWizardStep = 1),
                        child: const Text('Next Step (Preference)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                      ),
                    ),
                  ],
                ),
              ),
            ] else if (_currentWizardStep == 1) ...[
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.04),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Step 2: Choose Consistency Preference',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18, color: Colors.black, letterSpacing: -0.3),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Select the target texture consistency adapted for your baby.',
                      style: TextStyle(color: Colors.grey[600], fontSize: 13),
                    ),
                    const SizedBox(height: 24),
                    DropdownButtonFormField<String>(
                      initialValue: _texture,
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: const Color(0xFFF2F2F7),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      ),
                      items: appropriateTextures.map((textureOption) {
                        return DropdownMenuItem(
                          value: textureOption,
                          child: Text(textureOption, style: const TextStyle(fontSize: 15)),
                        );
                      }).toList(),
                      onChanged: (val) {
                        if (val != null) setState(() => _texture = val);
                      },
                    ),
                    const SizedBox(height: 32),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFF007AFF),
                              side: const BorderSide(color: Color(0xFF007AFF)),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                              padding: const EdgeInsets.symmetric(vertical: 14),
                            ),
                            onPressed: () => setState(() => _currentWizardStep = 0),
                            child: const Text('Back', style: TextStyle(fontWeight: FontWeight.bold)),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF007AFF),
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                              padding: const EdgeInsets.symmetric(vertical: 14),
                            ),
                            onPressed: _generate,
                            icon: const Icon(Icons.auto_awesome, size: 18),
                            label: const Text('Generate Recipe', style: TextStyle(fontWeight: FontWeight.bold)),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ] else if (_currentWizardStep == 2) ...[
              if (_loading)
                const Center(child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 60),
                  child: Column(
                    children: [
                      CircularProgressIndicator(color: Color(0xFF007AFF)),
                      SizedBox(height: 16),
                      Text('AI is creating your personalized recipe...', style: TextStyle(color: Colors.grey, fontWeight: FontWeight.w500)),
                    ],
                  ),
                ))
              else if (_generated != null) ...[
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.04),
                        blurRadius: 16,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.menu_book, color: Color(0xFF007AFF), size: 22),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _generated!.title,
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 22, color: Colors.black, letterSpacing: -0.5),
                            ),
                          ),
                        ],
                      ),
                      const Divider(height: 32, thickness: 0.5),
                      
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          _buildAppleRecipeMeta(Icons.timer_outlined, _generated!.duration),
                          _buildAppleRecipeMeta(Icons.bar_chart, _generated!.difficulty),
                          _buildAppleRecipeMeta(Icons.opacity, _texture),
                        ],
                      ),
                      const SizedBox(height: 24),

                      const Text(
                        'Nutritional Estimate',
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: Colors.black),
                      ),
                      const SizedBox(height: 12),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            _buildNutrientStat('Calories', '${_generated!.nutrients['calories']?.toStringAsFixed(0) ?? '0'} kcal', Colors.orange),
                            const SizedBox(width: 8),
                            _buildNutrientStat('Protein', '${_generated!.nutrients['protein']?.toStringAsFixed(1) ?? '0'}g', Colors.red),
                            const SizedBox(width: 8),
                            _buildNutrientStat('Carbs', '${_generated!.nutrients['carbs']?.toStringAsFixed(1) ?? '0'}g', Colors.blue),
                            const SizedBox(width: 8),
                            _buildNutrientStat('Fat', '${_generated!.nutrients['fat']?.toStringAsFixed(1) ?? '0'}g', Colors.green),
                            const SizedBox(width: 8),
                            _buildNutrientStat('Iron', '${_generated!.nutrients['iron']?.toStringAsFixed(1) ?? '0'}mg', Colors.purple),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),

                      const Text(
                        'Recipe Ingredients',
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: Colors.black),
                      ),
                      const SizedBox(height: 12),
                      ..._generated!.ingredients.map((ing) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            const Icon(Icons.check_circle_outline, size: 18, color: Colors.green),
                            const SizedBox(width: 10),
                            Text(ing, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
                          ],
                        ),
                      )),
                      const SizedBox(height: 24),

                      const Text(
                        'Preparation Steps',
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: Colors.black),
                      ),
                      const SizedBox(height: 12),
                      if (_generated!.steps.isNotEmpty) ...[
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF2F2F7),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'Step ${_currentStepIndex + 1} of ${_generated!.steps.length}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF007AFF),
                                      fontSize: 13,
                                      letterSpacing: -0.2,
                                    ),
                                  ),
                                  Row(
                                    children: List.generate(_generated!.steps.length, (index) {
                                      return Container(
                                        margin: const EdgeInsets.only(left: 3),
                                        width: 6,
                                        height: 6,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: index == _currentStepIndex
                                              ? const Color(0xFF007AFF)
                                              : Colors.grey[300],
                                        ),
                                      );
                                    }),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Text(
                                _generated!.steps[_currentStepIndex],
                                style: const TextStyle(
                                  fontSize: 16,
                                  height: 1.5,
                                  color: Colors.black87,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: const Color(0xFF007AFF),
                                side: const BorderSide(color: Color(0xFF007AFF)),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              onPressed: _currentStepIndex > 0
                                  ? () => setState(() => _currentStepIndex--)
                                  : null,
                              child: const Text('Previous'),
                            ),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF007AFF),
                                foregroundColor: Colors.white,
                                elevation: 0,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              onPressed: _currentStepIndex < _generated!.steps.length - 1
                                  ? () => setState(() => _currentStepIndex++)
                                  : null,
                              child: Text(_currentStepIndex == _generated!.steps.length - 1 ? 'Done' : 'Next'),
                            ),
                          ],
                        ),
                      ],
                      
                      if (_generated!.textureGuideline.isNotEmpty) ...[
                        const Divider(height: 32, thickness: 0.5),
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.orange[50],
                            border: Border.all(color: Colors.orange[100]!),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(Icons.warning_amber_rounded, color: Colors.orange[800], size: 22),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  _generated!.textureGuideline,
                                  style: TextStyle(color: Colors.orange[900], fontSize: 14, height: 1.4),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      
                      const Divider(height: 32, thickness: 0.5),
                      SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: OutlinedButton.icon(
                          onPressed: () {
                            setState(() {
                              _generated = null;
                              _selected.clear();
                              _currentWizardStep = 0;
                            });
                          },
                          icon: const Icon(Icons.refresh, color: Color(0xFF007AFF)),
                          label: const Text('Start New Recipe Wizard', style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF007AFF))),
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: Color(0xFF007AFF)),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                
                const SizedBox(height: 16),
                
                // Adjustment chat bar
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.04),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                    border: Border.all(color: Colors.grey[200]!),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  child: Row(
                    children: [
                      const Icon(Icons.chat_bubble_outline, color: Color(0xFF007AFF), size: 20),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: _adjustmentController,
                          decoration: const InputDecoration(
                            hintText: 'Adjust recipe: e.g., swap pear with apple...',
                            hintStyle: TextStyle(fontSize: 14, color: Colors.grey),
                            border: InputBorder.none,
                            contentPadding: EdgeInsets.symmetric(vertical: 12),
                          ),
                          style: const TextStyle(fontSize: 14),
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (_adjusting)
                        const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF007AFF)),
                        )
                      else
                        IconButton(
                          icon: const Icon(Icons.send, color: Color(0xFF007AFF), size: 20),
                          onPressed: _sendRecipeChatMessage,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildAppleRecipeMeta(IconData icon, String text) {
    return Row(
      children: [
        Icon(icon, size: 18, color: Colors.grey[600]),
        const SizedBox(width: 4),
        Text(text, style: TextStyle(color: Colors.grey[800], fontWeight: FontWeight.w500, fontSize: 14)),
      ],
    );
  }

  Widget _buildNutrientStat(String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.15)),
      ),
      child: Column(
        children: [
          Text(value, style: TextStyle(fontWeight: FontWeight.bold, color: color, fontSize: 14)),
          const SizedBox(height: 2),
          Text(label, style: TextStyle(fontSize: 11, color: Colors.grey[600], fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

// ------------------------------------
// ALLERGIES CENTER
// ------------------------------------
class GoogleAllergyScreen extends StatefulWidget {
  final DocumentReference babyRef;
  final List<MealLog> meals;
  final List<SymptomLog> symptomLogs;
  final List<StoolLog> stoolLogs;
  final Function(SymptomLog) onSymptomLogged;
  final Function(StoolLog) onStoolLogged;
  final Function(String) onSymptomRemoved;

  const GoogleAllergyScreen({
    super.key,
    required this.babyRef,
    required this.meals,
    required this.symptomLogs,
    required this.stoolLogs,
    required this.onSymptomLogged,
    required this.onStoolLogged,
    required this.onSymptomRemoved,
  });

  @override
  State<GoogleAllergyScreen> createState() => _GoogleAllergyScreenState();
}

class _GoogleAllergyScreenState extends State<GoogleAllergyScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  final TextEditingController _notesController = TextEditingController();
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _avoidFoodController = TextEditingController();
  String _severity = 'Mild';
  String _searchQuery = '';
  final Set<String> _selectedSymptoms = {};
  bool _isAutoLogging = false;

  final List<Map<String, dynamic>> _symptomCatalog = const [
    {'name': 'Skin Rash / Hives', 'category': 'Major', 'desc': 'Red bumps, spots or raised patches on skin'},
    {'name': 'Spit-up / Reflux', 'category': 'Major', 'desc': 'Frequent spitting up or vomiting after eating'},
    {'name': 'Colic / Abdominal Pain', 'category': 'Major', 'desc': 'Persistent crying, arching back, or gas discomfort'},
    {'name': 'Diarrhea', 'category': 'Major', 'desc': 'Frequent, loose, watery or mucus-containing stool'},
    {'name': 'Fussiness / Irritability', 'category': 'Major', 'desc': 'Unusual irritability or trouble sleeping after meals'},
    {'name': 'Bloating / Excess Gas', 'category': 'Major', 'desc': 'Swollen baby tummy or painful gas buildup'},
    {'name': 'Redness around mouth', 'category': 'Major', 'desc': 'Localized skin redness near lips after feeding'},
    {'name': 'Vomiting', 'category': 'Secondary', 'desc': 'Forceful vomiting (not simple spit-up)'},
    {'name': 'Wheezing / Coughing', 'category': 'Secondary', 'desc': 'Respiratory congestion or whistling sounds'},
    {'name': 'Runny Nose / Congestion', 'category': 'Secondary', 'desc': 'Watery discharge or blocked nasal pathways'},
    {'name': 'Swelling (Face / Lips)', 'category': 'Secondary', 'desc': 'Puffiness around eyes, mouth or face'},
    {'name': 'Constipation', 'category': 'Secondary', 'desc': 'Hard, dry, infrequent stool straining'},
    {'name': 'Eczema Flaring', 'category': 'Secondary', 'desc': 'Dry, itchy patches of skin flaring up'},
    {'name': 'Blood in Stool', 'category': 'Secondary', 'desc': 'Specks of bright red blood in diaper stool'},
    {'name': 'Diaper Rash', 'category': 'Secondary', 'desc': 'Persistent redness in the diaper region'},
    {'name': 'Itching / Scratching', 'category': 'Secondary', 'desc': 'Baby rubbing eyes, nose, or scratching skin'},
    {'name': 'Lethargy / Sleepiness', 'category': 'Secondary', 'desc': 'Excessive sleepiness or lack of alert energy'},
    {'name': 'Loose Green Stool', 'category': 'Secondary', 'desc': 'Stool containing yellow-green mucus'},
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _notesController.dispose();
    _searchController.dispose();
    _avoidFoodController.dispose();
    super.dispose();
  }

  Future<void> _logSymptomWithAi() async {
    final note = _notesController.text.trim();
    if (note.isEmpty && _selectedSymptoms.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select at least one symptom or describe what happened.')),
      );
      return;
    }

    setState(() => _isAutoLogging = true);

    final prompt = "A baby exhibited: ${_selectedSymptoms.join(', ')}. Parent note: '$note'. "
        "Return JSON: {\"suspectedAllergy\": String, \"rationale\": String}";

    try {
      final resText = await AIService.findOutAllergy(prompt);
      final allergyName = resText['suspectedAllergy'] ?? 'General Sensitivity';
      final details = resText['rationale'] ?? 'Reacted with: ${_selectedSymptoms.join(', ')}. $note';
      
      widget.onSymptomLogged(SymptomLog(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        dateTime: DateTime.now(),
        type: 'Suspected $allergyName',
        severity: _severity,
        notes: '$details (Symptoms: ${_selectedSymptoms.join(', ')})',
      ));

      _notesController.clear();
      setState(() => _selectedSymptoms.clear());

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Logged suspected sensitivity: $allergyName'), backgroundColor: Colors.green),
      );
    } catch (e) {
      widget.onSymptomLogged(SymptomLog(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        dateTime: DateTime.now(),
        type: 'Symptom Reaction',
        severity: _severity,
        notes: note.isEmpty ? 'Reaction logged manually.' : note,
      ));
      _notesController.clear();
      setState(() => _selectedSymptoms.clear());
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Logged symptom manually.')));
    } finally {
      setState(() => _isAutoLogging = false);
    }
  }



  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      appBar: AppBar(
        title: const Text(
          'Sensitivities & AI',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 26, color: Colors.black, letterSpacing: -0.5),
        ),
        backgroundColor: const Color(0xFFF2F2F7),
        elevation: 0,
        scrolledUnderElevation: 0,
        bottom: TabBar(
          controller: _tabController,
          labelColor: const Color(0xFF007AFF),
          unselectedLabelColor: Colors.grey[600],
          indicatorColor: const Color(0xFF007AFF),
          indicatorSize: TabBarIndicatorSize.label,
          dividerColor: Colors.transparent,
          tabs: const [
            Tab(icon: Icon(Icons.sick_outlined), text: 'Log'),
            Tab(icon: Icon(Icons.forum_outlined), text: 'AI Chat'),
            Tab(icon: Icon(Icons.history_outlined), text: 'History'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        physics: const NeverScrollableScrollPhysics(),
        children: [
          _buildSymptomLoggerTab(),
          _buildAiChatTab(),
          _buildHistoryTab(),
        ],
      ),
    );
  }

  Widget _buildSymptomLoggerTab() {
    final query = _searchQuery.toLowerCase().trim();
    final List<Map<String, dynamic>> filteredSymptoms = _symptomCatalog.where((symptom) {
      final nameMatches = symptom['name'].toString().toLowerCase().contains(query);
      return nameMatches || symptom['desc'].toString().toLowerCase().contains(query);
    }).toList();

    return Container(
      color: const Color(0xFFF2F2F7),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.04),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      child: TextField(
                        controller: _notesController,
                        decoration: const InputDecoration(
                          labelText: 'Observation notes',
                          hintText: 'e.g. skin redness, spit up after feeding',
                          border: InputBorder.none,
                          floatingLabelStyle: TextStyle(color: Color(0xFF007AFF)),
                        ),
                      ),
                    ),
                    const Divider(height: 1, thickness: 0.5),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      child: DropdownButtonFormField<String>(
                        value: _severity,
                        decoration: const InputDecoration(labelText: 'Severity', border: InputBorder.none, floatingLabelStyle: TextStyle(color: Color(0xFF007AFF))),
                        items: const [
                          DropdownMenuItem(value: 'Mild', child: Text('Mild')),
                          DropdownMenuItem(value: 'Moderate', child: Text('Moderate')),
                          DropdownMenuItem(value: 'Severe', child: Text('Severe')),
                        ],
                        onChanged: (val) {
                          if (val != null) setState(() => _severity = val);
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.04),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Add Food to Avoid / Allergy', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.black)),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _avoidFoodController,
                              decoration: InputDecoration(
                                hintText: 'e.g. Peanut, Soy, Egg',
                                filled: true,
                                fillColor: const Color(0xFFF2F2F7),
                                contentPadding: const EdgeInsets.symmetric(vertical: 10, horizontal: 16),
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFFF3B30), // Apple Red
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                            ),
                            onPressed: () {
                              final food = _avoidFoodController.text.trim();
                              if (food.isNotEmpty) {
                                widget.onSymptomLogged(SymptomLog(
                                  id: DateTime.now().millisecondsSinceEpoch.toString(),
                                  dateTime: DateTime.now(),
                                  type: 'Avoid Food: $food',
                                  severity: 'Severe',
                                  notes: 'Added to avoid list. This food will not be recommended in meal plans.',
                                ));
                                _avoidFoodController.clear();
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text('Added $food to avoid list.'),
                                    backgroundColor: const Color(0xFFFF3B30),
                                  ),
                                );
                              }
                            },
                            child: const Text('Add', style: TextStyle(fontWeight: FontWeight.bold)),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.04),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Theme(
                  data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                  child: ExpansionTile(
                    title: const Text('Select Symptoms', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.black)),
                    subtitle: Text(
                      _selectedSymptoms.isEmpty ? 'Tap to select symptoms' : '${_selectedSymptoms.length} chosen',
                      style: TextStyle(fontSize: 13, color: Colors.grey[600]),
                    ),
                    childrenPadding: const EdgeInsets.only(bottom: 12),
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                        child: TextField(
                          controller: _searchController,
                          decoration: InputDecoration(
                            hintText: 'Search symptoms...',
                            prefixIcon: const Icon(Icons.search, size: 18),
                            suffixIcon: _searchQuery.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(Icons.clear, size: 16),
                                    onPressed: () {
                                      _searchController.clear();
                                      setState(() => _searchQuery = '');
                                    })
                                : null,
                            filled: true,
                            fillColor: const Color(0xFFF2F2F7),
                            contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 12),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                          ),
                          onChanged: (val) => setState(() => _searchQuery = val),
                        ),
                      ),
                      const Divider(height: 16, thickness: 0.5),
                      if (filteredSymptoms.isEmpty)
                        const Padding(
                          padding: EdgeInsets.all(16),
                          child: Center(child: Text('No matching symptoms found.', style: TextStyle(color: Colors.grey, fontSize: 13))),
                        )
                      else
                        ...List.generate(filteredSymptoms.length, (index) {
                          final item = filteredSymptoms[index];
                          final name = item['name'] as String;
                          final isLast = index == filteredSymptoms.length - 1;
                          return Column(
                            children: [
                              CheckboxListTile(
                                value: _selectedSymptoms.contains(name),
                                dense: true,
                                activeColor: const Color(0xFF007AFF),
                                contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                                title: Text(name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                                subtitle: Text(item['desc'], style: TextStyle(fontSize: 11, color: Colors.grey[600])),
                                onChanged: (val) => setState(() => val == true ? _selectedSymptoms.add(name) : _selectedSymptoms.remove(name)),
                              ),
                              if (!isLast) const Divider(height: 1, thickness: 0.5, indent: 16, endIndent: 16),
                            ],
                          );
                        }),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton.icon(
                onPressed: _isAutoLogging ? null : _logSymptomWithAi,
                icon: _isAutoLogging
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.auto_awesome, size: 18),
                label: Text(_isAutoLogging ? 'AI Analyzing...' : 'AI Analyze & Log Sensitivity', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF007AFF),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  elevation: 0,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAiChatTab() {
    return Container(
      color: const Color(0xFFF2F2F7),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF007AFF),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  elevation: 0,
                ),
                onPressed: () async {
                  final doc = await widget.babyRef.collection('allergy_chats').add({
                    'dateTime': DateTime.now().toIso8601String(),
                    'title': 'Consultation: ${DateTime.now().day}/${DateTime.now().month} ${DateTime.now().hour}:${DateTime.now().minute.toString().padLeft(2, "0")}',
                  });
                  await doc.collection('messages').add({
                    'dateTime': DateTime.now().toIso8601String(),
                    'text': "Hello! I am your NuBaby Allergy Expert AI Assistant. You can describe your baby's symptoms, ask about feeding guidelines, or attach a photo of a rash or meal plate. How can I support you today?",
                    'isUser': false,
                  });
                  if (context.mounted) {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => AllergyChatSessionScreen(
                          babyRef: widget.babyRef,
                          chatId: doc.id,
                          title: 'AI Consultation',
                        ),
                      ),
                    );
                  }
                },
                icon: const Icon(Icons.add, size: 20),
                label: const Text('Start New Consultation Chat', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
              ),
            ),
          ),
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: widget.babyRef.collection('allergy_chats').orderBy('dateTime', descending: true).snapshots(),
              builder: (context, snap) {
                if (!snap.hasData) {
                  return const Center(child: CircularProgressIndicator(color: Color(0xFF007AFF)));
                }
                final docs = snap.data!.docs;
                if (docs.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24.0),
                      child: Text(
                        'No consultation chats yet. Click above to start a new chat with the Allergy AI.',
                        style: const TextStyle(color: Colors.grey, fontSize: 14),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: docs.length,
                  itemBuilder: (context, index) {
                    final doc = docs[index];
                    final data = doc.data() as Map<String, dynamic>;
                    final title = data['title'] ?? 'AI Chat';
                    final dateStr = data['dateTime'] != null
                        ? DateTime.tryParse(data['dateTime']) != null
                            ? "${DateTime.parse(data['dateTime']).day}/${DateTime.parse(data['dateTime']).month}"
                            : ""
                        : "";
                    return Card(
                      color: Colors.white,
                      elevation: 0,
                      margin: const EdgeInsets.only(bottom: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      child: ListTile(
                        leading: const CircleAvatar(
                          backgroundColor: Color(0xFFE8F0FE),
                          child: Icon(Icons.forum_outlined, color: Color(0xFF007AFF)),
                        ),
                        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                        subtitle: Text(dateStr.isNotEmpty ? 'Created $dateStr' : 'Active Chat', style: TextStyle(color: Colors.grey[600], fontSize: 12)),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(Icons.delete_outline, color: Color(0xFFFF3B30)),
                              onPressed: () async {
                                final confirm = await showDialog<bool>(
                                  context: context,
                                  builder: (context) => AlertDialog(
                                    title: const Text('Delete Chat'),
                                    content: const Text('Are you sure you want to delete this consultation chat history?'),
                                    actions: [
                                      TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
                                      TextButton(
                                        onPressed: () => Navigator.pop(context, true),
                                        child: const Text('Delete', style: TextStyle(color: Colors.red)),
                                      ),
                                    ],
                                  ),
                                );
                                if (confirm == true) {
                                  await widget.babyRef.collection('allergy_chats').doc(doc.id).delete();
                                }
                              },
                            ),
                            const Icon(Icons.arrow_forward_ios, size: 14, color: Colors.grey),
                          ],
                        ),
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => AllergyChatSessionScreen(
                                babyRef: widget.babyRef,
                                chatId: doc.id,
                                title: title,
                              ),
                            ),
                          );
                        },
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryTab() {
    return Container(
      color: const Color(0xFFF2F2F7),
      child: widget.symptomLogs.isEmpty
          ? const Center(child: Text('No logged sensitivities or symptoms yet.', style: TextStyle(color: Colors.grey)))
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(left: 4, bottom: 12),
                    child: Text('Logged Sensitivities & Symptoms', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.black)),
                  ),
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.03),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Column(
                        children: List.generate(widget.symptomLogs.length, (index) {
                          final log = widget.symptomLogs[index];
                          final isLast = index == widget.symptomLogs.length - 1;
                          return Column(
                            children: [
                              ListTile(
                                leading: const CircleAvatar(
                                  backgroundColor: Color(0xFFFFECEB),
                                  child: Icon(Icons.warning_amber_rounded, color: Color(0xFFFF3B30)),
                                ),
                                title: Text('${log.type} (${log.severity})', style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFFFF3B30), fontSize: 14)),
                                subtitle: Text(log.notes, style: TextStyle(color: Colors.grey[600], fontSize: 12)),
                                trailing: IconButton(
                                  icon: const Icon(Icons.delete_outline, color: Color(0xFFFF3B30)),
                                  onPressed: () => widget.onSymptomRemoved(log.id),
                                ),
                              ),
                              if (!isLast) const Divider(height: 1, thickness: 0.5, indent: 70),
                            ],
                          );
                        }),
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

// ------------------------------------
// GROWTH SCREEN
class GoogleGrowthScreen extends StatefulWidget {
  final BabyProfile baby;
  final File? babyPhoto;
  final DocumentReference babyRef;
  final List<GrowthRecord> records;
  final List<TeethingLog> teethingLogs;
  final List<MealLog> mealLogs;
  final List<SymptomLog> symptomLogs;
  final Function(GrowthRecord) onRecordAdded;
  final Function(TeethingLog) onTeethAdded;

  const GoogleGrowthScreen({
    super.key,
    required this.baby,
    this.babyPhoto,
    required this.babyRef,
    required this.records,
    required this.teethingLogs,
    required this.mealLogs,
    required this.symptomLogs,
    required this.onRecordAdded,
    required this.onTeethAdded,
  });

  @override
  State<GoogleGrowthScreen> createState() => _GoogleGrowthScreenState();
}

class _GoogleGrowthScreenState extends State<GoogleGrowthScreen> {
  final TextEditingController _weight = TextEditingController();
  final TextEditingController _height = TextEditingController();
  final TextEditingController _head = TextEditingController();

  final GlobalKey _keyGrowthEntry = GlobalKey();
  final GlobalKey _keyGrowthHistory = GlobalKey();
  final GlobalKey _keyTeething = GlobalKey();
  final GlobalKey _keyWellnessStats = GlobalKey();

  void _scrollToTile(GlobalKey key) {
    Future.delayed(const Duration(milliseconds: 250), () {
      final context = key.currentContext;
      if (context != null) {
        Scrollable.ensureVisible(
          context,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeInOut,
        );
      }
    });
  }

  // Teething Controller Form State
  String _selectedTooth = 'Central Incisor';
  String _selectedToothStatus = 'Emerging';

  void _showEditProfileDialog() async {
    final nameController = TextEditingController(text: widget.baby.name);
    DateTime selectedBirthDate = widget.baby.birthDate;
    File? updatedPhoto;
    String? currentPhotoUrl = widget.baby.photoUrl;
    bool isSaving = false;

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Edit Child Profile', style: TextStyle(fontWeight: FontWeight.bold)),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Photo selector
                    GestureDetector(
                      onTap: () async {
                        final picker = ImagePicker();
                        final picked = await picker.pickImage(source: ImageSource.gallery);
                        if (picked != null) {
                          setDialogState(() {
                            updatedPhoto = File(picked.path);
                          });
                        }
                      },
                      child: CircleAvatar(
                        radius: 40,
                        backgroundColor: const Color(0xFFE8F0FE),
                        backgroundImage: updatedPhoto != null
                            ? FileImage(updatedPhoto!)
                            : (currentPhotoUrl != null && currentPhotoUrl.startsWith('http')
                                ? NetworkImage(currentPhotoUrl) as ImageProvider
                                : null),
                        child: updatedPhoto == null && (currentPhotoUrl == null || !currentPhotoUrl.startsWith('http'))
                            ? const Icon(Icons.camera_alt, size: 30, color: Color(0xFF1A73E8))
                            : null,
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: nameController,
                      decoration: const InputDecoration(labelText: 'Name', border: OutlineInputBorder()),
                    ),
                    const SizedBox(height: 16),
                    ListTile(
                      shape: RoundedRectangleBorder(
                        side: const BorderSide(color: Colors.grey),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      title: Text('Birthdate: ${selectedBirthDate.day}/${selectedBirthDate.month}/${selectedBirthDate.year}'),
                      trailing: const Icon(Icons.calendar_today),
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: selectedBirthDate,
                          firstDate: DateTime.now().subtract(const Duration(days: 1000)),
                          lastDate: DateTime.now(),
                        );
                        if (picked != null) {
                          setDialogState(() {
                            selectedBirthDate = picked;
                          });
                        }
                      },
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isSaving ? null : () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: isSaving
                      ? null
                      : () async {
                          if (nameController.text.trim().isEmpty) return;
                          setDialogState(() => isSaving = true);
                          
                          String? photoUrl = currentPhotoUrl;
                          if (updatedPhoto != null) {
                            photoUrl = await CloudinaryService.uploadImage(updatedPhoto!);
                          }

                          await widget.babyRef.update({
                            'name': nameController.text.trim(),
                            'birthDate': selectedBirthDate.toIso8601String(),
                            'photoUrl': photoUrl,
                          });

                          if (context.mounted) {
                            Navigator.pop(context);
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Profile updated successfully!'),
                                backgroundColor: Color(0xFF1E8E3E),
                              ),
                            );
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF1A73E8),
                    foregroundColor: Colors.white,
                  ),
                  child: isSaving
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                      : const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _submit() {
    final w = double.tryParse(_weight.text) ?? 0;
    final h = double.tryParse(_height.text) ?? 0;
    final hc = double.tryParse(_head.text) ?? 0;
    if (w > 0 && h > 0 && hc > 0) {
      widget.onRecordAdded(GrowthRecord(dateTime: DateTime.now(), weightKg: w, heightCm: h, headCircumferenceCm: hc));
      _weight.clear();
      _height.clear();
      _head.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Growth record added!'), backgroundColor: Color(0xFF1E8E3E)),
      );
    }
  }

  void _submitTooth() {
    widget.onTeethAdded(TeethingLog(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      dateTime: DateTime.now(),
      toothName: _selectedTooth,
      status: _selectedToothStatus,
    ));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Logged $_selectedTooth!'), backgroundColor: const Color(0xFF1E8E3E)),
    );
  }

  void _deleteLastGrowthRecord() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    
    // Find all custom entries (where ID is not null)
    final customRecords = widget.records.where((r) => r.id != null).toList();
    if (customRecords.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No custom logged records to delete.')),
      );
      return;
    }

    final latest = customRecords.last;
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Last Entry'),
        content: Text('Are you sure you want to delete the last growth entry (${latest.weightKg} kg, ${latest.heightCm} cm)?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          TextButton(
            onPressed: () async {
              final messenger = ScaffoldMessenger.of(context);
              Navigator.pop(context);
              await FirebaseFirestore.instance
                  .collection('users')
                  .doc(uid)
                  .collection('babies')
                  .doc(widget.baby.id)
                  .collection('growth')
                  .doc(latest.id)
                  .delete();
              messenger.showSnackBar(
                const SnackBar(content: Text('Latest growth record deleted.'), backgroundColor: Colors.orange),
              );
            },
            child: const Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }

  void _deleteLastTeethingLog() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || widget.teethingLogs.isEmpty) return;

    final latest = widget.teethingLogs.first; // sorted descending
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Last Tooth Log'),
        content: Text('Delete teething event: ${latest.toothName} (${latest.status})?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          TextButton(
            onPressed: () async {
              final messenger = ScaffoldMessenger.of(context);
              Navigator.pop(context);
              await FirebaseFirestore.instance
                  .collection('users')
                  .doc(uid)
                  .collection('babies')
                  .doc(widget.baby.id)
                  .collection('teething')
                  .doc(latest.id)
                  .delete();
              messenger.showSnackBar(
                const SnackBar(content: Text('Latest teething log deleted.'), backgroundColor: Colors.orange),
              );
            },
            child: const Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }

  String _getBmiStatus(double bmi) {
    if (bmi < 13.5) return 'Underweight';
    if (bmi < 17.5) return 'Healthy Weight';
    if (bmi < 19.0) return 'Overweight Risk';
    return 'Obese Risk';
  }

  Color _getBmiColor(double bmi) {
    if (bmi < 13.5) return const Color(0xFFFF9500); // Apple Orange
    if (bmi < 17.5) return const Color(0xFF34C759); // Apple Green
    if (bmi < 19.0) return const Color(0xFFFF9500); // Apple Orange
    return const Color(0xFFFF3B30); // Apple Red
  }

  String _getBmiDescription(double bmi) {
    if (bmi < 13.5) return 'Baby may need more energy-dense foods. Focus on healthy fats and consult a pediatrician.';
    if (bmi < 17.5) return 'Your baby is in a healthy BMI range. Keep up the nutrient-rich meal schedules!';
    if (bmi < 19.0) return 'Slightly above WHO median averages. Focus on wholesome fiber, veggies, and active playtime.';
    return 'Higher percentile range. Review portions and seek guidance from your pediatrician.';
  }

  @override
  Widget build(BuildContext context) {
    // Only calculate BMI and build spots using entries that the user actually logged (which have non-null IDs)
    final customRecords = widget.records.where((r) => r.id != null).toList();
    final bool hasCustomData = customRecords.isNotEmpty;

    double latestBmi = 0.0;
    if (hasCustomData) {
      final latestRecord = customRecords.last;
      final heightM = latestRecord.heightCm / 100.0;
      latestBmi = heightM > 0 ? latestRecord.weightKg / (heightM * heightM) : 0.0;
    }

    // Build data spots using only custom records to reflect changes correctly
    final weightSpots = customRecords.asMap().entries.map((e) => FlSpot(e.key.toDouble(), e.value.weightKg)).toList();
    final heightSpots = customRecords.asMap().entries.map((e) => FlSpot(e.key.toDouble(), e.value.heightCm)).toList();
    final bmiSpots = customRecords.asMap().entries.map((e) {
      final hM = e.value.heightCm / 100.0;
      final bmiVal = hM > 0 ? e.value.weightKg / (hM * hM) : 0.0;
      return FlSpot(e.key.toDouble(), bmiVal);
    }).toList();

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        backgroundColor: const Color(0xFFF2F2F7),
        appBar: AppBar(
          title: const Text(
            'Child Profile',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 26, color: Colors.black, letterSpacing: -0.5),
          ),
          backgroundColor: const Color(0xFFF2F2F7),
          elevation: 0,
          scrolledUnderElevation: 0,
          actions: [
            IconButton(
              icon: const Icon(Icons.edit_outlined, color: Color(0xFF007AFF)),
              onPressed: _showEditProfileDialog,
            ),
          ],
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 1. Profile Identity Header Card
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.04),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                padding: const EdgeInsets.all(20),
                child: Row(
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: const Color(0xFFF2F2F7), width: 3),
                      ),
                      child: widget.baby.photoUrl != null && (widget.baby.photoUrl!.startsWith('http://') || widget.baby.photoUrl!.startsWith('https://'))
                          ? CircleAvatar(
                              radius: 38,
                              backgroundImage: NetworkImage(widget.baby.photoUrl!),
                            )
                          : (widget.babyPhoto == null
                              ? const CircleAvatar(
                                  radius: 38,
                                  backgroundColor: Color(0xFFF2F2F7),
                                  child: Icon(Icons.face_rounded, size: 44, color: Color(0xFF007AFF)),
                                )
                              : CircleAvatar(
                                  radius: 38,
                                  backgroundImage: FileImage(widget.babyPhoto!),
                                )),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.baby.name,
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              color: Colors.black,
                              letterSpacing: -0.5,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            widget.baby.ageText,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: Colors.grey[600],
                            ),
                          ),
                          const SizedBox(height: 10),
                          if (hasCustomData)
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFE8F0FE),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: const Text(
                                    'BMI Logged',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF007AFF),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: _getBmiColor(latestBmi).withOpacity(0.1),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    _getBmiStatus(latestBmi),
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: _getBmiColor(latestBmi),
                                    ),
                                  ),
                                ),
                              ],
                            )
                          else
                            Text(
                              'No growth data logged.',
                              style: TextStyle(fontSize: 12, color: Colors.grey[500], fontStyle: FontStyle.italic),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // 2. BMI Pediatric Guidelines Result
              if (hasCustomData) ...[
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.04),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.info_outline, color: _getBmiColor(latestBmi), size: 24),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'BMI Wellness Interpretation',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Colors.black),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _getBmiDescription(latestBmi),
                              style: TextStyle(fontSize: 12.5, color: Colors.grey[700], height: 1.4),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],

              // 3. Sliding Growth Graphs
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.04),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    const TabBar(
                      indicatorColor: Color(0xFF007AFF),
                      labelColor: Color(0xFF007AFF),
                      unselectedLabelColor: Colors.grey,
                      indicatorSize: TabBarIndicatorSize.tab,
                      dividerColor: Colors.transparent,
                      tabs: [
                        Tab(text: 'Weight'),
                        Tab(text: 'Height'),
                        Tab(text: 'BMI'),
                      ],
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      height: 200,
                      child: TabBarView(
                        children: [
                          _buildLineChart(weightSpots, 'kg', const Color(0xFF007AFF)),
                          _buildLineChart(heightSpots, 'cm', const Color(0xFF34C759)),
                          _buildLineChart(bmiSpots, 'index', const Color(0xFFFF9500)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // 4. Options Grouped Section
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.04),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    // A. Add Growth Record Panel
                    ExpansionTile(
                      key: _keyGrowthEntry,
                      onExpansionChanged: (expanded) {
                        if (expanded) _scrollToTile(_keyGrowthEntry);
                      },
                      shape: const Border(),
                      collapsedShape: const Border(),
                      leading: const Icon(Icons.add_chart_rounded, color: Color(0xFF007AFF)),
                      title: const Text('Add Growth Entry', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Colors.black)),
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: _weight,
                                      decoration: InputDecoration(
                                        labelText: 'Weight (kg)',
                                        filled: true,
                                        fillColor: const Color(0xFFF2F2F7),
                                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                                      ),
                                      keyboardType: TextInputType.number,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: TextField(
                                      controller: _height,
                                      decoration: InputDecoration(
                                        labelText: 'Height (cm)',
                                        filled: true,
                                        fillColor: const Color(0xFFF2F2F7),
                                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                                      ),
                                      keyboardType: TextInputType.number,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: TextField(
                                      controller: _head,
                                      decoration: InputDecoration(
                                        labelText: 'Head (cm)',
                                        filled: true,
                                        fillColor: const Color(0xFFF2F2F7),
                                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                                      ),
                                      keyboardType: TextInputType.number,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              SizedBox(
                                width: double.infinity,
                                height: 46,
                                child: ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF007AFF),
                                    foregroundColor: Colors.white,
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                    elevation: 0,
                                  ),
                                  onPressed: _submit,
                                  icon: const Icon(Icons.add),
                                  label: const Text('Add Entry', style: TextStyle(fontWeight: FontWeight.bold)),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 1, indent: 56, endIndent: 16, color: Color(0xFFF2F2F7)),

                    // B. Growth History
                    ExpansionTile(
                      key: _keyGrowthHistory,
                      onExpansionChanged: (expanded) {
                        if (expanded) _scrollToTile(_keyGrowthHistory);
                      },
                      shape: const Border(),
                      collapsedShape: const Border(),
                      leading: const Icon(Icons.history_rounded, color: Color(0xFF34C759)),
                      title: const Text('Growth History', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Colors.black)),
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                          child: Column(
                            children: [
                                  ListView.builder(
                                  shrinkWrap: true,
                                  physics: const NeverScrollableScrollPhysics(),
                                  itemCount: widget.records.where((r) => r.id != null).length,
                                  itemBuilder: (context, index) {
                                    final customList = widget.records.where((r) => r.id != null).toList();
                                    final r = customList[customList.length - 1 - index];
                                    return ListTile(
                                      contentPadding: EdgeInsets.zero,
                                      title: Text('${r.weightKg} kg • ${r.heightCm} cm', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                                      subtitle: Text('Head: ${r.headCircumferenceCm} cm • ${r.dateTime.day}/${r.dateTime.month}/${r.dateTime.year}', style: const TextStyle(fontSize: 12)),
                                      trailing: index == 0
                                          ? IconButton(
                                              icon: const Icon(Icons.delete_forever_rounded, color: Color(0xFFFF3B30), size: 20),
                                              onPressed: _deleteLastGrowthRecord,
                                            )
                                          : null,
                                    );
                                  },
                                ),
                              if (widget.records.where((r) => r.id != null).isNotEmpty) ...[
                                const Divider(),
                                TextButton.icon(
                                  style: TextButton.styleFrom(foregroundColor: const Color(0xFFFF3B30)),
                                  onPressed: _deleteLastGrowthRecord,
                                  icon: const Icon(Icons.delete_sweep_rounded),
                                  label: const Text('Delete Last Entry'),
                                ),
                              ]
                            ],
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 1, indent: 56, endIndent: 16, color: Color(0xFFF2F2F7)),

                    // C. Teething Milestone Tracker
                    ExpansionTile(
                      key: _keyTeething,
                      onExpansionChanged: (expanded) {
                        if (expanded) _scrollToTile(_keyTeething);
                      },
                      shape: const Border(),
                      collapsedShape: const Border(),
                      leading: const Icon(Icons.child_care_rounded, color: Color(0xFFFF9500)),
                      title: const Text('Teething Milestones', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Colors.black)),
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              DropdownButtonFormField<String>(
                                initialValue: _selectedTooth,
                                decoration: InputDecoration(
                                  labelText: 'Tooth',
                                  filled: true,
                                  fillColor: const Color(0xFFF2F2F7),
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                                ),
                                items: const [
                                  DropdownMenuItem(value: 'Central Incisor', child: Text('Central Incisor')),
                                  DropdownMenuItem(value: 'Lateral Incisor', child: Text('Lateral Incisor')),
                                  DropdownMenuItem(value: 'Canine', child: Text('Canine')),
                                  DropdownMenuItem(value: 'Molar', child: Text('Molar')),
                                ],
                                onChanged: (val) {
                                  if (val != null) setState(() => _selectedTooth = val);
                                },
                              ),
                              const SizedBox(height: 12),
                              DropdownButtonFormField<String>(
                                initialValue: _selectedToothStatus,
                                decoration: InputDecoration(
                                  labelText: 'Status',
                                  filled: true,
                                  fillColor: const Color(0xFFF2F2F7),
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                                ),
                                items: const [
                                  DropdownMenuItem(value: 'Emerging', child: Text('Emerging')),
                                  DropdownMenuItem(value: 'Erupted', child: Text('Erupted')),
                                  DropdownMenuItem(value: 'Painful', child: Text('Painful')),
                                ],
                                onChanged: (val) {
                                  if (val != null) setState(() => _selectedToothStatus = val);
                                },
                              ),
                              const SizedBox(height: 12),
                              SizedBox(
                                width: double.infinity,
                                height: 46,
                                child: OutlinedButton.icon(
                                  onPressed: _submitTooth,
                                  icon: const Icon(Icons.star_border),
                                  label: const Text('Log Teething Event', style: TextStyle(fontWeight: FontWeight.bold)),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: const Color(0xFF007AFF),
                                    side: const BorderSide(color: Color(0xFF007AFF)),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                  ),
                                ),
                              ),
                              if (widget.teethingLogs.isNotEmpty) ...[
                                const Divider(height: 24),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    const Text('Logs History:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.grey)),
                                    TextButton(
                                      style: TextButton.styleFrom(foregroundColor: const Color(0xFFFF3B30), padding: EdgeInsets.zero),
                                      onPressed: _deleteLastTeethingLog,
                                      child: const Text('Delete Last', style: TextStyle(fontSize: 12)),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                SizedBox(
                                  height: 72,
                                  child: ListView.builder(
                                    scrollDirection: Axis.horizontal,
                                    itemCount: widget.teethingLogs.length,
                                    itemBuilder: (context, idx) {
                                      final t = widget.teethingLogs[idx];
                                      return Card(
                                        color: const Color(0xFFF2F2F7),
                                        elevation: 0,
                                        margin: const EdgeInsets.only(right: 8),
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                          child: Column(
                                            mainAxisAlignment: MainAxisAlignment.center,
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(t.toothName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11)),
                                              Text(t.status, style: const TextStyle(fontSize: 10, color: Color(0xFF34C759))),
                                            ],
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 1, indent: 56, endIndent: 16, color: Color(0xFFF2F2F7)),

                    // D. Wellness Statistics Summary
                    ExpansionTile(
                      key: _keyWellnessStats,
                      onExpansionChanged: (expanded) {
                        if (expanded) _scrollToTile(_keyWellnessStats);
                      },
                      shape: const Border(),
                      collapsedShape: const Border(),
                      leading: const Icon(Icons.analytics_outlined, color: Colors.grey),
                      title: const Text('Wellness Statistics', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Colors.black)),
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: Row(
                            children: [
                              Expanded(
                                child: _buildStatBadge('Meals Eaten', '${widget.mealLogs.length}', Icons.restaurant_menu, const Color(0xFF34C759)),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _buildStatBadge('Sensitivities', '${widget.symptomLogs.length}', Icons.warning_amber, const Color(0xFFFF3B30)),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _buildStatBadge('Teeth Logged', '${widget.teethingLogs.length}', Icons.child_care, const Color(0xFF007AFF)),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLineChart(List<FlSpot> spots, String yUnit, Color lineColor) {
    if (spots.isEmpty) {
      return const Center(child: Text('No entries logged yet.'));
    }
    
    // Prevent excessive zooming by calculating dynamic bounds with padding margins
    double minY = spots.map((s) => s.y).reduce((a, b) => a < b ? a : b);
    double maxY = spots.map((s) => s.y).reduce((a, b) => a > b ? a : b);
    double diff = maxY - minY;
    
    if (diff < 1.0) {
      minY = (minY - 2.0).clamp(0.0, double.infinity);
      maxY = maxY + 2.0;
    } else {
      minY = (minY - (diff * 0.25)).clamp(0.0, double.infinity);
      maxY = maxY + (diff * 0.25);
    }

    return LineChart(
      LineChartData(
        minY: minY,
        maxY: maxY,
        gridData: const FlGridData(show: false),
        titlesData: const FlTitlesData(
          show: false,
        ),
        borderData: FlBorderData(show: false),
        lineBarsData: [
          LineChartBarData(
            spots: spots,
            isCurved: true,
            color: lineColor,
            barWidth: 4,
            belowBarData: BarAreaData(show: true, color: lineColor.withOpacity(0.08)),
          ),
        ],
      ),
    );
  }

  Widget _buildStatBadge(String title, String val, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF2F2F7),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(height: 4),
          Text(val, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          const SizedBox(height: 2),
          Text(title, style: TextStyle(fontSize: 10, color: Colors.grey[600]), textAlign: TextAlign.center),
        ],
      ),
    );
  }
}

class GoogleLogo extends StatelessWidget {
  final double size;
  const GoogleLogo({super.key, this.size = 24});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(size, size),
      painter: _GoogleLogoPainter(),
    );
  }
}

class _GoogleLogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final double r = size.width / 2;
    final center = Offset(r, r);
    final double strokeWidth = r * 0.4;
    final Rect outerRect = Rect.fromCircle(center: center, radius: r);
    final Rect innerRect = Rect.fromCircle(center: center, radius: r - strokeWidth);

    // 1. Blue segment (Right side, including horizontal bar)
    final bluePaint = Paint()..color = const Color(0xFF4285F4)..style = PaintingStyle.fill;
    final Path bluePath = Path()
      ..moveTo(r, r - strokeWidth / 2)
      ..lineTo(r * 2 - 0.5, r - strokeWidth / 2)
      ..arcTo(outerRect, 0.0, 0.75, false)
      ..lineTo(r + (r - strokeWidth) * math.cos(0.75), r + (r - strokeWidth) * math.sin(0.75))
      ..arcTo(innerRect, 0.75, -0.75, false)
      ..lineTo(r, r + strokeWidth / 2)
      ..close();
    canvas.drawPath(bluePath, bluePaint);

    // 2. Green segment (Bottom)
    final greenPaint = Paint()..color = const Color(0xFF34A853)..style = PaintingStyle.fill;
    final Path greenPath = Path()
      ..moveTo(r + r * math.cos(0.75), r + r * math.sin(0.75))
      ..arcTo(outerRect, 0.75, 1.62, false)
      ..lineTo(r + (r - strokeWidth) * math.cos(2.37), r + (r - strokeWidth) * math.sin(2.37))
      ..arcTo(innerRect, 2.37, -1.62, false)
      ..close();
    canvas.drawPath(greenPath, greenPaint);

    // 3. Yellow segment (Left)
    final yellowPaint = Paint()..color = const Color(0xFFFBBC05)..style = PaintingStyle.fill;
    final Path yellowPath = Path()
      ..moveTo(r + r * math.cos(2.37), r + r * math.sin(2.37))
      ..arcTo(outerRect, 2.37, 1.54, false)
      ..lineTo(r + (r - strokeWidth) * math.cos(3.91), r + (r - strokeWidth) * math.sin(3.91))
      ..arcTo(innerRect, 3.91, -1.54, false)
      ..close();
    canvas.drawPath(yellowPath, yellowPaint);

    // 4. Red segment (Top)
    final redPaint = Paint()..color = const Color(0xFFEA4335)..style = PaintingStyle.fill;
    final Path redPath = Path()
      ..moveTo(r + r * math.cos(3.91), r + r * math.sin(3.91))
      ..arcTo(outerRect, 3.91, 2.37, false)
      ..lineTo(r * 2 - 0.5, r - strokeWidth / 2)
      ..lineTo(r, r - strokeWidth / 2)
      ..lineTo(r, r + strokeWidth / 2)
      ..arcTo(innerRect, 0.0, -2.37, false)
      ..close();
    canvas.drawPath(redPath, redPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ------------------------------------
// BABY SELECTION PAGE
// ------------------------------------
class BabySelectionPage extends StatelessWidget {
  final void Function(BabyProfile, File?) onBabySelected;
  final VoidCallback onLogout;

  const BabySelectionPage({
    super.key,
    required this.onBabySelected,
    required this.onLogout,
  });

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF9FBFD), // Extremely soft, modern blue-grey background
      appBar: AppBar(
        title: const Text(
          'NuBaby Profiles',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 22, letterSpacing: -0.5, color: Color(0xFF1A1F26)),
        ),
        centerTitle: false,
        elevation: 0,
        backgroundColor: Colors.transparent,
        actions: [
          Container(
            margin: const EdgeInsets.only(right: 16),
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0xFFE8ECEF)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.03),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                )
              ],
            ),
            child: IconButton(
              icon: const Icon(Icons.logout_rounded, color: Color(0xFFD93025), size: 20),
              onPressed: onLogout,
              tooltip: 'Log Out',
            ),
          )
        ],
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('users')
            .doc(uid)
            .collection('babies')
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final docs = snapshot.data?.docs ?? [];
          final babies = docs.map((doc) {
            final data = doc.data() as Map<String, dynamic>;
            return BabyProfile.fromMap(data, doc.id);
          }).toList();

          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Select Profile',
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.8,
                    color: Color(0xFF1A73E8), // Beautiful Google Blue theme title
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Welcome back! Choose a profile to track pediatric health, growth development, and AI nutrition.',
                  style: TextStyle(fontSize: 14, color: Colors.grey[600], height: 1.4),
                ),
                const SizedBox(height: 32),
                Expanded(
                  child: GridView.builder(
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      crossAxisSpacing: 16,
                      mainAxisSpacing: 16,
                      childAspectRatio: 0.85, // Widen columns to prevent visual squeezing
                    ),
                    itemCount: babies.length + 1,
                    itemBuilder: (context, index) {
                      if (index == babies.length) {
                        // "Add Baby" Card Redesign
                        return InkWell(
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => OnboardingPage(
                                  onOnboardSuccess: (profile, photo) async {
                                    showDialog(
                                      context: context,
                                      barrierDismissible: false,
                                      builder: (context) => const Center(child: CircularProgressIndicator()),
                                    );
                                    String? uploadedUrl;
                                    if (photo != null) {
                                      uploadedUrl = await CloudinaryService.uploadImage(photo);
                                    }
                                    final docRef = FirebaseFirestore.instance
                                        .collection('users')
                                        .doc(uid)
                                        .collection('babies')
                                        .doc();
                                    
                                    await docRef.set({
                                      'name': profile.name,
                                      'birthDate': profile.birthDate.toIso8601String(),
                                      'currentWeightKg': profile.currentWeightKg,
                                      'currentHeightCm': profile.currentHeightCm,
                                      'currentHeadCircumferenceCm': profile.currentHeadCircumferenceCm,
                                      'photoUrl': uploadedUrl ?? photo?.path,
                                    });
                                    if (context.mounted) {
                                      Navigator.pop(context); // Pop loading dialog
                                      Navigator.pop(context); // Pop onboarding page
                                    }
                                  },
                                ),
                              ),
                            );
                          },
                          borderRadius: BorderRadius.circular(32),
                          child: Container(
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(32),
                              border: Border.all(
                                color: const Color(0xFFF1F3F4),
                                width: 1.5,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.03),
                                  blurRadius: 14,
                                  offset: const Offset(0, 8),
                                )
                              ],
                            ),
                            child: const Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                CircleAvatar(
                                  radius: 24,
                                  backgroundColor: Color(0xFFE8F0FE),
                                  child: Icon(Icons.add_rounded, size: 28, color: Color(0xFF1A73E8)),
                                ),
                                SizedBox(height: 10),
                                Text(
                                  'Add Baby',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFF1A73E8),
                                    fontSize: 14,
                                    letterSpacing: -0.2,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }

                      final baby = babies[index];
                      final isNetworkPhoto = baby.photoUrl != null && (baby.photoUrl!.startsWith('http://') || baby.photoUrl!.startsWith('https://'));
                      final photoFile = (!isNetworkPhoto && baby.photoUrl != null) ? File(baby.photoUrl!) : null;

                      return Stack(
                        children: [
                          InkWell(
                            onTap: () => onBabySelected(baby, photoFile),
                            borderRadius: BorderRadius.circular(32),
                            child: Container(
                              width: double.infinity,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(32),
                                border: Border.all(color: const Color(0xFFF1F3F4), width: 1.5),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.03),
                                    blurRadius: 14,
                                    offset: const Offset(0, 8),
                                  )
                                ],
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 12.0),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Container(
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        border: Border.all(color: const Color(0xFFE8F0FE), width: 2.5),
                                        boxShadow: [
                                          BoxShadow(
                                            color: Colors.black.withValues(alpha: 0.04),
                                            blurRadius: 8,
                                            offset: const Offset(0, 3),
                                          )
                                        ],
                                      ),
                                      child: isNetworkPhoto
                                          ? CircleAvatar(
                                              radius: 30,
                                              backgroundImage: NetworkImage(baby.photoUrl!),
                                            )
                                          : (photoFile == null || !photoFile.existsSync()
                                              ? const CircleAvatar(
                                                  radius: 30,
                                                  backgroundColor: Color(0xFFE8F0FE),
                                                  child: Icon(
                                                    Icons.child_care_rounded,
                                                    size: 30,
                                                    color: Color(0xFF1A73E8),
                                                  ),
                                                )
                                              : CircleAvatar(
                                                  radius: 30,
                                                  backgroundImage: FileImage(photoFile),
                                                )),
                                    ),
                                    const SizedBox(height: 10),
                                    FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        baby.name,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w900,
                                          fontSize: 15,
                                          color: Color(0xFF1A1F26),
                                          letterSpacing: -0.4,
                                          height: 1.2,
                                        ),
                                        textAlign: TextAlign.center,
                                        maxLines: 1,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        baby.ageText,
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: Color(0xFF1E8E3E), // Google Green accent
                                          height: 1.2,
                                        ),
                                        textAlign: TextAlign.center,
                                        maxLines: 1,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFF8F9FA),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          '${baby.currentWeightKg} kg • ${baby.currentHeightCm} cm',
                                          style: TextStyle(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.bold,
                                            color: Colors.grey[700],
                                            height: 1.2,
                                          ),
                                          maxLines: 1,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            top: 8,
                            right: 8,
                            child: Container(
                              height: 32,
                              width: 32,
                              decoration: BoxDecoration(
                                color: const Color(0xFFFCE8E6), // Light red soft bg
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: IconButton(
                                padding: EdgeInsets.zero,
                                icon: const Icon(Icons.delete_rounded, color: Color(0xFFD93025), size: 16),
                                onPressed: () {
                                  showDialog(
                                    context: context,
                                    builder: (context) => AlertDialog(
                                      title: const Text('Remove Profile'),
                                      content: Text('Are you sure you want to remove ${baby.name}? This will permanently delete their data.'),
                                      actions: [
                                        TextButton(
                                          onPressed: () => Navigator.pop(context),
                                          child: const Text('Cancel'),
                                        ),
                                        TextButton(
                                          onPressed: () async {
                                            Navigator.pop(context);
                                            await FirebaseFirestore.instance
                                                .collection('users')
                                                .doc(uid)
                                                .collection('babies')
                                                .doc(baby.id)
                                                .delete();
                                          },
                                          child: const Text('Remove', style: TextStyle(color: Colors.red)),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

// ------------------------------------
// ALLERGY CHAT SESSION SCREEN (FULL SCREEN ROUTE)
// ------------------------------------
class AllergyChatSessionScreen extends StatefulWidget {
  final DocumentReference babyRef;
  final String chatId;
  final String title;

  const AllergyChatSessionScreen({
    super.key,
    required this.babyRef,
    required this.chatId,
    required this.title,
  });

  @override
  State<AllergyChatSessionScreen> createState() => _AllergyChatSessionScreenState();
}

class _AllergyChatSessionScreenState extends State<AllergyChatSessionScreen> {
  final TextEditingController _chatInputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  bool _isLoading = false;
  File? _selectedImage;

  @override
  void dispose() {
    _chatInputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _pickImage(ImageSource source) async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: source);
    if (picked != null) {
      setState(() {
        _selectedImage = File(picked.path);
      });
    }
  }

  Future<void> _sendChatMessage() async {
    final text = _chatInputController.text.trim();
    if (text.isEmpty && _selectedImage == null) return;

    setState(() => _isLoading = true);
    _chatInputController.clear();
    final localImage = _selectedImage;
    setState(() => _selectedImage = null);

    try {
      String? imageUrl;
      if (localImage != null) {
        imageUrl = await CloudinaryService.uploadImage(localImage);
      }

      // 1. Add User Message to Firestore
      final messageRef = widget.babyRef
          .collection('allergy_chats')
          .doc(widget.chatId)
          .collection('messages')
          .doc();

      await messageRef.set({
        'text': text,
        'isUser': true,
        'dateTime': DateTime.now().toIso8601String(),
        if (imageUrl != null) 'imageUrl': imageUrl,
      });

      _scrollToBottom();

      // 2. Query Firestore/AI to get allergy response
      final messagesSnap = await widget.babyRef
          .collection('allergy_chats')
          .doc(widget.chatId)
          .collection('messages')
          .orderBy('dateTime', descending: false)
          .get();

      final List<Map<String, dynamic>> history = [];
      for (var doc in messagesSnap.docs) {
        final data = doc.data();
        final textVal = data['text'] as String? ?? '';
        final isUserMsg = data['isUser'] as bool? ?? false;
        final imgUrl = data['imageUrl'] as String?;
        history.add({
          'role': isUserMsg ? 'user' : 'model',
          'content': textVal,
          if (imgUrl != null) 'imageUrl': imgUrl,
        });
      }

      // Call AIService
      final aiResRaw = await AIService.chatAllergy(
        history: history,
        image: localImage,
      );

      // Parse suspectedAllergy regex from AI text response: [SUSPECTED_ALLERGY: Allergy Name]
      String? suspectedAllergy;
      final regExp = RegExp(r'\[SUSPECTED_ALLERGY:\s*([^\]]+)\]');
      final match = regExp.firstMatch(aiResRaw);
      if (match != null) {
        suspectedAllergy = match.group(1)?.trim();
      }
      final cleanedAiText = aiResRaw.replaceAll(regExp, '').trim();

      // Add AI reply to Firestore
      await widget.babyRef
          .collection('allergy_chats')
          .doc(widget.chatId)
          .collection('messages')
          .add({
        'text': cleanedAiText,
        'isUser': false,
        'dateTime': DateTime.now().toIso8601String(),
        if (suspectedAllergy != null && suspectedAllergy.isNotEmpty)
          'suspectedAllergy': suspectedAllergy,
      });

      _scrollToBottom();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to send message: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _quickLogAllergy(String allergy) async {
    await widget.babyRef.collection('symptoms').add({
      'dateTime': DateTime.now().toIso8601String(),
      'type': 'Suspected $allergy',
      'severity': 'Moderate',
      'notes': 'Logged quickly from AI chat recommendations.',
    });
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Logged suspected sensitivity: $allergy'), backgroundColor: Colors.green),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0.5,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new, color: Color(0xFF007AFF)),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          widget.title,
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            color: Colors.black,
            fontSize: 18,
          ),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: StreamBuilder<QuerySnapshot>(
                stream: widget.babyRef
                    .collection('allergy_chats')
                    .doc(widget.chatId)
                    .collection('messages')
                    .orderBy('dateTime', descending: false)
                    .snapshots(),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final docs = snapshot.data?.docs ?? [];
                  if (docs.isEmpty) {
                    return const Center(
                      child: Text('No messages yet.', style: TextStyle(color: Colors.grey)),
                    );
                  }

                  // Scroll to bottom after frame
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (_scrollController.hasClients) {
                      _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
                    }
                  });

                  return ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.all(16),
                    itemCount: docs.length,
                    itemBuilder: (context, index) {
                      final doc = docs[index];
                      final data = doc.data() as Map<String, dynamic>;
                      final isUser = data['isUser'] as bool? ?? false;
                      final text = data['text'] as String? ?? '';
                      final imageUrl = data['imageUrl'] as String?;
                      final suspectedAllergy = data['suspectedAllergy'] as String?;

                      return _buildChatBubble(isUser, text, imageUrl, suspectedAllergy);
                    },
                  );
                },
              ),
            ),
            if (_selectedImage != null)
              Container(
                color: Colors.white,
                padding: const EdgeInsets.all(8),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.file(_selectedImage!, width: 60, height: 60, fit: BoxFit.cover),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text('Selected image to upload', style: TextStyle(fontSize: 12, color: Colors.grey[600])),
                    ),
                    IconButton(
                      icon: const Icon(Icons.cancel, color: Colors.red),
                      onPressed: () => setState(() => _selectedImage = null),
                    ),
                  ],
                ),
              ),
            Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: Color(0xFFE5E5EA), width: 0.5)),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.photo_library_outlined, color: Color(0xFF007AFF)),
                    onPressed: () => _pickImage(ImageSource.gallery),
                  ),
                  IconButton(
                    icon: const Icon(Icons.camera_alt_outlined, color: Color(0xFF007AFF)),
                    onPressed: () => _pickImage(ImageSource.camera),
                  ),
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFFF2F2F7),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: const Color(0xFFE5E5EA), width: 0.5),
                      ),
                      child: TextField(
                        controller: _chatInputController,
                        style: const TextStyle(fontSize: 15),
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _sendChatMessage(),
                        decoration: const InputDecoration(
                          hintText: 'Type a message...',
                          hintStyle: TextStyle(color: Colors.grey, fontSize: 15),
                          border: InputBorder.none,
                          contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (_isLoading)
                    const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF007AFF)),
                    )
                  else
                    IconButton(
                      icon: const Icon(Icons.send_rounded, color: Color(0xFF007AFF)),
                      onPressed: _sendChatMessage,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChatBubble(bool isUser, String text, String? imageUrl, String? suspectedAllergy) {
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.8),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: isUser ? const Color(0xFF007AFF) : const Color(0xFFE5E5EA),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (imageUrl != null) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.network(imageUrl, fit: BoxFit.cover),
              ),
              const SizedBox(height: 8),
            ],
            Text(
              text,
              style: TextStyle(
                color: isUser ? Colors.white : Colors.black87,
                fontSize: 15,
                height: 1.3,
              ),
            ),
            if (suspectedAllergy != null && suspectedAllergy.isNotEmpty) ...[
              const Divider(height: 16, thickness: 0.5, color: Colors.grey),
              Row(
                children: [
                  const Icon(Icons.insights, color: Colors.purple, size: 16),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'AI Suspects: $suspectedAllergy',
                      style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.purple, fontSize: 12),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                height: 32,
                child: ElevatedButton.icon(
                  onPressed: () => _quickLogAllergy(suspectedAllergy),
                  icon: const Icon(Icons.add_alert, size: 14),
                  label: const Text('Add to Sensitivity Log', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.purple[700],
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    elevation: 0,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class ScanNutrientsScreen extends StatefulWidget {
  final List<PlannedMeal> plannedMeals;
  final Function(MealLog) onMealLogged;

  const ScanNutrientsScreen({
    super.key,
    required this.plannedMeals,
    required this.onMealLogged,
  });

  @override
  State<ScanNutrientsScreen> createState() => _ScanNutrientsScreenState();
}

class _ScanNutrientsScreenState extends State<ScanNutrientsScreen> {
  File? _image;
  bool _isAnalyzing = false;
  MealLog? _scannedMeal;

  void _pickImage(ImageSource source) async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: source);
    if (picked == null) return;

    setState(() {
      _image = File(picked.path);
      _isAnalyzing = true;
      _scannedMeal = null;
    });

    try {
      String? uploadedUrl;
      try {
        uploadedUrl = await CloudinaryService.uploadImage(_image!);
      } catch (e) {
        debugPrint("Cloudinary upload failed: $e");
      }

      final meal = await AIService.scanPlate(picked.path, imageUrl: uploadedUrl);
      if (mounted) {
        setState(() {
          _scannedMeal = meal;
          _isAnalyzing = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isAnalyzing = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Failed to analyze plate nutrients.')),
        );
      }
    }
  }

  void _onAteClicked() {
    if (_scannedMeal == null) return;

    showModalBottomSheet<int>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return Container(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'How much did they eat?',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF1A1F26)),
              ),
              const SizedBox(height: 8),
              Text(
                'Select portion size of ${_scannedMeal!.title} consumed.',
                style: TextStyle(color: Colors.grey[600], fontSize: 13),
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [10, 25, 50, 75, 100].map((percentage) {
                  return ChoiceChip(
                    label: Text('$percentage%'),
                    selected: false,
                    onSelected: (_) {
                      Navigator.pop(context, percentage);
                    },
                  );
                }).toList(),
              ),
            ],
          ),
        );
      },
    ).then((portion) {
      if (portion == null) return;
      final factor = portion / 100.0;

      final Map<String, double> adjustedNutrients = {};
      _scannedMeal!.nutrients.forEach((key, value) {
        adjustedNutrients[key] = value * factor;
      });

      bool isGoodInPlan = false;
      final scanTitleLower = _scannedMeal!.title.toLowerCase();
      
      for (var pm in widget.plannedMeals) {
        final pmTitleLower = pm.title.toLowerCase();
        if (scanTitleLower.contains(pmTitleLower) || pmTitleLower.contains(scanTitleLower)) {
          isGoodInPlan = true;
          break;
        }
        for (var ing in pm.ingredients) {
          final ingLower = ing.toLowerCase();
          if (scanTitleLower.contains(ingLower) || ingLower.contains(scanTitleLower)) {
            isGoodInPlan = true;
            break;
          }
        }
      }

      final loggedMeal = _scannedMeal!.copyWith(
        acceptance: isGoodInPlan ? 'Liked' : 'Disliked',
        nutrients: adjustedNutrients,
      );

      widget.onMealLogged(loggedMeal);
      Navigator.pop(context);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF9FBFD),
      appBar: AppBar(
        title: const Text('Know Your Nutrients', style: TextStyle(fontWeight: FontWeight.bold)),
        elevation: 0,
        backgroundColor: Colors.transparent,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            if (_image == null) ...[
              const SizedBox(height: 40),
              Container(
                width: double.infinity,
                height: 200,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: const Color(0xFFE8ECEF), width: 2),
                ),
                child: const Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.camera_alt_outlined, size: 48, color: Color(0xFF1A73E8)),
                    SizedBox(height: 12),
                    Text(
                      'Scan a Plate',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF1A1F26)),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Capture or upload an image to identify nutrients',
                      style: TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 32),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF1A73E8),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        elevation: 0,
                      ),
                      onPressed: () => _pickImage(ImageSource.camera),
                      icon: const Icon(Icons.camera_alt),
                      label: const Text('Take Photo', style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF1A73E8),
                        side: const BorderSide(color: Color(0xFF1A73E8)),
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      ),
                      onPressed: () => _pickImage(ImageSource.gallery),
                      icon: const Icon(Icons.photo_library),
                      label: const Text('Upload Photo', style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ),
                ],
              ),
            ] else ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: Image.file(_image!, height: 200, width: double.infinity, fit: BoxFit.cover),
              ),
              const SizedBox(height: 24),
              if (_isAnalyzing) ...[
                const CircularProgressIndicator(color: Color(0xFF1A73E8)),
                const SizedBox(height: 16),
                const Text('Analyzing plate nutrients using AI...', style: TextStyle(color: Colors.grey)),
              ] else if (_scannedMeal != null) ...[
                Builder(
                  builder: (context) {
                    bool isGoodInPlan = false;
                    final scanTitleLower = _scannedMeal!.title.toLowerCase();
                    for (var pm in widget.plannedMeals) {
                      final pmTitleLower = pm.title.toLowerCase();
                      if (scanTitleLower.contains(pmTitleLower) || pmTitleLower.contains(scanTitleLower)) {
                        isGoodInPlan = true;
                        break;
                      }
                      for (var ing in pm.ingredients) {
                        final ingLower = ing.toLowerCase();
                        if (scanTitleLower.contains(ingLower) || ingLower.contains(scanTitleLower)) {
                          isGoodInPlan = true;
                          break;
                        }
                      }
                    }

                    return Card(
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                      color: Colors.white,
                      elevation: 0,
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _scannedMeal!.title,
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                            ),
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: isGoodInPlan ? const Color(0xFFE6F4EA) : const Color(0xFFFCE8E6),
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    isGoodInPlan ? Icons.check_circle : Icons.warning_amber_rounded,
                                    color: isGoodInPlan ? const Color(0xFF1E8E3E) : const Color(0xFFD93025),
                                    size: 20,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          isGoodInPlan ? "Suggest to Eat" : "Suggest not to Eat",
                                          style: TextStyle(
                                            color: isGoodInPlan ? const Color(0xFF1E8E3E) : const Color(0xFFD93025),
                                            fontWeight: FontWeight.bold,
                                            fontSize: 14,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          isGoodInPlan
                                              ? "Matches today's planner recommendations."
                                              : "This meal or its ingredients are not part of today's plan.",
                                          style: TextStyle(
                                            color: isGoodInPlan ? const Color(0xFF1E8E3E).withValues(alpha: 0.8) : const Color(0xFFD93025).withValues(alpha: 0.8),
                                            fontSize: 12,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 20),
                            const Text(
                              'Estimated Portion & Weight:',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Colors.grey),
                            ),
                        const SizedBox(height: 6),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: _scannedMeal!.ingredients.map((ing) {
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4.0),
                              child: Row(
                                children: [
                                  const Icon(Icons.circle, size: 6, color: Color(0xFF1A73E8)),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      ing,
                                      style: const TextStyle(fontSize: 13, color: Colors.black87),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 20),
                        const Divider(),
                        const SizedBox(height: 12),
                        const Text(
                          'Estimated Nutrients:',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Colors.grey),
                        ),
                        const SizedBox(height: 12),
                        _buildNutrientRow('Calories', '${_scannedMeal!.nutrients['calories']?.toInt()} kcal'),
                        _buildNutrientRow('Protein', '${_scannedMeal!.nutrients['protein']?.toStringAsFixed(1)} g'),
                        _buildNutrientRow('Carbs', '${_scannedMeal!.nutrients['carbs']?.toStringAsFixed(1)} g'),
                        _buildNutrientRow('Fat', '${_scannedMeal!.nutrients['fat']?.toStringAsFixed(1)} g'),
                        _buildNutrientRow('Iron', '${_scannedMeal!.nutrients['iron']?.toStringAsFixed(2)} mg'),
                      ],
                    ),
                  ),
                );
              },
            ),
                const SizedBox(height: 24),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF1E8E3E),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                          elevation: 0,
                        ),
                        onPressed: _onAteClicked,
                        icon: const Icon(Icons.check_circle_outline),
                        label: const Text('Ate', style: TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFFD93025),
                          side: const BorderSide(color: Color(0xFFD93025)),
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        ),
                        onPressed: () {
                          Navigator.pop(context);
                        },
                        icon: const Icon(Icons.cancel_outlined),
                        label: const Text("Didn't Eat", style: TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildNutrientRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 14, color: Colors.black87)),
          Text(value, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF1A1F26))),
        ],
      ),
    );
  }
}

class GoogleTimelineScreen extends StatelessWidget {
  final Stream<List<MealLog>> mealLogsStream;
  final Function(String) onMealLogRemoved;

  const GoogleTimelineScreen({
    super.key,
    required this.mealLogsStream,
    required this.onMealLogRemoved,
  });

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<MealLog>>(
      stream: mealLogsStream,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return Scaffold(
            backgroundColor: const Color(0xFFF2F2F7),
            appBar: AppBar(
              title: const Text('Timeline Logs', style: TextStyle(fontWeight: FontWeight.bold)),
              centerTitle: false,
              elevation: 0,
              backgroundColor: Colors.transparent,
            ),
            body: const Center(child: CircularProgressIndicator()),
          );
        }

        final logs = snapshot.data ?? [];

        return Scaffold(
          backgroundColor: const Color(0xFFF2F2F7), // iOS style background
          appBar: AppBar(
            title: const Text('Timeline Logs', style: TextStyle(fontWeight: FontWeight.bold)),
            centerTitle: false,
            elevation: 0,
            backgroundColor: Colors.transparent,
          ),
          body: logs.isEmpty
              ? const Center(
                  child: Text(
                    'No meals logged yet today.',
                    style: TextStyle(color: Colors.grey, fontSize: 15),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: logs.length,
                  itemBuilder: (context, index) {
                    final log = logs[index];
                    return Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.02),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          )
                        ],
                      ),
                      child: ListTile(
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => MealLogDetailsScreen(log: log),
                            ),
                          );
                        },
                        title: Text(log.title, style: const TextStyle(fontWeight: FontWeight.bold)),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_outline, color: Color(0xFFD93025), size: 20),
                          onPressed: () {
                            showDialog(
                              context: context,
                              builder: (BuildContext ctx) {
                                return AlertDialog(
                                  title: const Text('Remove Log'),
                                  content: const Text('Are you sure you want to remove this meal log?'),
                                  actions: [
                                    TextButton(
                                      child: const Text('Cancel'),
                                      onPressed: () => Navigator.pop(ctx),
                                    ),
                                    TextButton(
                                      child: const Text('Remove', style: TextStyle(color: Color(0xFFD93025))),
                                      onPressed: () {
                                        onMealLogRemoved(log.id);
                                        Navigator.pop(ctx);
                                      },
                                    ),
                                  ],
                                );
                              },
                            );
                          },
                        ),
                      ),
                    );
                  },
                ),
        );
      },
    );
  }
}

class MealLogDetailsScreen extends StatelessWidget {
  final MealLog log;

  const MealLogDetailsScreen({super.key, required this.log});

  @override
  Widget build(BuildContext context) {
    final isLiked = log.acceptance == 'Liked';
    final isDisliked = log.acceptance == 'Disliked';
    final isRefused = log.acceptance == 'Refused';

    Color statusBg = const Color(0xFFF1F3F4);
    Color statusText = Colors.black87;
    IconData statusIcon = Icons.info_outline;

    if (isLiked) {
      statusBg = const Color(0xFFE6F4EA);
      statusText = const Color(0xFF1E8E3E);
      statusIcon = Icons.thumb_up_alt_rounded;
    } else if (isDisliked) {
      statusBg = const Color(0xFFFCE8E6);
      statusText = const Color(0xFFD93025);
      statusIcon = Icons.thumb_down_alt_rounded;
    } else if (isRefused) {
      statusBg = const Color(0xFFFFEFE3);
      statusText = const Color(0xFFE8711A);
      statusIcon = Icons.cancel_rounded;
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF2F2F7),
      appBar: AppBar(
        title: const Text('Log Details', style: TextStyle(fontWeight: FontWeight.bold)),
        centerTitle: false,
        elevation: 0,
        backgroundColor: Colors.transparent,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Title Card
            Card(
              elevation: 0,
              color: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      log.title,
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 22, color: Color(0xFF1A1F26)),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: statusBg,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(statusIcon, color: statusText, size: 16),
                          const SizedBox(width: 6),
                          Text(
                            log.acceptance,
                            style: TextStyle(fontWeight: FontWeight.bold, color: statusText, fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Logged on: ${log.dateTime.day}/${log.dateTime.month}/${log.dateTime.year} at ${log.dateTime.hour.toString().padLeft(2, '0')}:${log.dateTime.minute.toString().padLeft(2, '0')}',
                      style: TextStyle(color: Colors.grey[600], fontSize: 13),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Ingredients & Texture Card
            Card(
              elevation: 0,
              color: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Meal Properties', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    const SizedBox(height: 16),
                    _buildPropertyRow('Ingredients', log.ingredients.join(', ')),
                    const Divider(),
                    _buildPropertyRow('Texture Guidance', log.texture),
                    if (log.refusalNotes != null && log.refusalNotes!.isNotEmpty) ...[
                      const Divider(),
                      _buildPropertyRow('Refusal Notes', log.refusalNotes!),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Nutrients Card
            Card(
              elevation: 0,
              color: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Nutrient Breakdown', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    const SizedBox(height: 16),
                    _buildNutrientRow('Calories', '${log.nutrients['calories']?.toInt()} kcal'),
                    _buildNutrientRow('Protein', '${log.nutrients['protein']?.toStringAsFixed(1)} g'),
                    _buildNutrientRow('Carbs', '${log.nutrients['carbs']?.toStringAsFixed(1)} g'),
                    _buildNutrientRow('Fat', '${log.nutrients['fat']?.toStringAsFixed(1)} g'),
                    _buildNutrientRow('Iron', '${log.nutrients['iron']?.toStringAsFixed(2)} mg'),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPropertyRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 13, color: Colors.grey, fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Text(value, style: const TextStyle(fontSize: 15, color: Colors.black87)),
        ],
      ),
    );
  }

  Widget _buildNutrientRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 14, color: Colors.black87)),
          Text(value, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF1A1F26))),
        ],
      ),
    );
  }
}

class GoogleHydrationScreen extends StatefulWidget {
  final BabyProfile baby;
  final DocumentReference babyRef;

  const GoogleHydrationScreen({
    super.key,
    required this.baby,
    required this.babyRef,
  });

  @override
  State<GoogleHydrationScreen> createState() => _GoogleHydrationScreenState();
}

class _GoogleHydrationScreenState extends State<GoogleHydrationScreen> with TickerProviderStateMixin {
  late AnimationController _waveController;
  late AnimationController _progressController;
  double _targetProgress = 0.0;

  @override
  void initState() {
    super.initState();
    _waveController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat();

    _progressController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
  }

  @override
  void dispose() {
    _waveController.dispose();
    _progressController.dispose();
    super.dispose();
  }

  void _logWater(double amount) async {
    await widget.babyRef.collection('hydration').add({
      'amountMl': amount,
      'dateTime': DateTime.now().toIso8601String(),
      'type': 'Water',
    });
  }

  @override
  Widget build(BuildContext context) {
    final age = widget.baby.ageInMonths;
    double targetMl = 240.0;
    String scheduleAdvice = "";

    if (age < 6) {
      targetMl = 0.0;
      scheduleAdvice = "Babies under 6 months do not need water. Breastmilk or formula provides 100% of their daily hydration.";
    } else if (age <= 12) {
      targetMl = 240.0;
      scheduleAdvice = "Offer 30ml - 60ml at a time, up to 240ml daily. Give water after meals in a cup to practice swallowing.";
    } else {
      targetMl = 480.0;
      scheduleAdvice = "Offer 60ml - 120ml at a time, target 480ml daily. Keep a cup of water accessible throughout active play hours.";
    }

    return StreamBuilder<QuerySnapshot>(
      stream: widget.babyRef.collection('hydration').snapshots(),
      builder: (context, snapshot) {
        double loggedToday = 0.0;
        if (snapshot.hasData) {
          final today = DateTime.now();
          for (var doc in snapshot.data!.docs) {
            final data = doc.data() as Map<String, dynamic>;
            final timeStr = data['dateTime'] as String?;
            if (timeStr != null) {
              final date = DateTime.tryParse(timeStr);
              if (date != null &&
                  date.year == today.year &&
                  date.month == today.month &&
                  date.day == today.day) {
                loggedToday += (data['amountMl'] as num).toDouble();
              }
            }
          }
        }

        final targetRatio = targetMl > 0 ? (loggedToday / targetMl).clamp(0.0, 1.0) : 0.0;
        if (targetRatio != _targetProgress) {
          _targetProgress = targetRatio;
          _progressController.animateTo(
            _targetProgress,
            curve: Curves.easeOutCubic,
          );
        }

        return Scaffold(
          backgroundColor: const Color(0xFFF2F2F7),
          appBar: AppBar(
            title: const Text('Water & Hydration', style: TextStyle(fontWeight: FontWeight.bold)),
            centerTitle: false,
            elevation: 0,
            backgroundColor: Colors.transparent,
          ),
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // Cup Card with Animation
                Card(
                  elevation: 0,
                  color: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 32.0, horizontal: 24.0),
                    child: Column(
                      children: [
                        const Text(
                          "Today's Hydration Log",
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.grey),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          "${loggedToday.toInt()} / ${targetMl.toInt()} ml",
                          style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w900, color: Color(0xFF007AFF)),
                        ),
                        const SizedBox(height: 32),
                        // Glass Cup container
                        Container(
                          width: 140,
                          height: 200,
                          decoration: BoxDecoration(
                            border: Border.all(color: Colors.grey[300]!, width: 4),
                            borderRadius: const BorderRadius.vertical(
                              bottom: Radius.circular(24),
                              top: Radius.circular(8),
                            ),
                            color: Colors.grey[50]!,
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: AnimatedBuilder(
                            animation: Listenable.merge([_progressController, _waveController]),
                            builder: (context, child) {
                              return CustomPaint(
                                painter: WavePainter(
                                  _progressController.value,
                                  _waveController.value,
                                ),
                              );
                            },
                          ),
                        ),
                        const SizedBox(height: 32),
                        // Buttons
                        if (targetMl > 0) ...[
                          const Text(
                            "Tap to Log Water Drank",
                            style: TextStyle(fontWeight: FontWeight.bold, color: Colors.black54),
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            alignment: WrapAlignment.center,
                            spacing: 12,
                            runSpacing: 12,
                            children: [
                              _buildWaterButton(50),
                              _buildWaterButton(100),
                              _buildWaterButton(150),
                            ],
                          ),
                        ] else ...[
                          const Text(
                            "Hydration met by feeds.",
                            style: TextStyle(color: Colors.grey, fontStyle: FontStyle.italic),
                          )
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                // Advice / Schedule Card
                Card(
                  elevation: 0,
                  color: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(Icons.info_outline, color: Color(0xFF007AFF)),
                            SizedBox(width: 8),
                            Text(
                              "Pediatric Hydration Guidelines",
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.black),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Text(
                          scheduleAdvice,
                          style: const TextStyle(fontSize: 14, color: Colors.black87, height: 1.5),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildWaterButton(double amount) {
    return ElevatedButton(
      style: ElevatedButton.styleFrom(
        backgroundColor: const Color(0xFFE8F0FE),
        foregroundColor: const Color(0xFF007AFF),
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      ),
      onPressed: () => _logWater(amount),
      child: Text(
        "+${amount.toInt()} ml",
        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
      ),
    );
  }
}

class WavePainter extends CustomPainter {
  final double progress;
  final double waveAnimation;

  WavePainter(this.progress, this.waveAnimation);

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) return;
    final paint = Paint()
      ..color = const Color(0xFF007AFF).withValues(alpha: 0.8)
      ..style = PaintingStyle.fill;

    final path = Path();
    final y = size.height * (1.0 - progress);

    path.moveTo(0, y);
    for (double x = 0; x <= size.width; x++) {
      final waveHeight = size.height * 0.04 * (1.0 - progress).clamp(0.1, 0.9);
      final angle = (x / size.width * 2 * 3.14159) + (waveAnimation * 2 * 3.14159);
      path.lineTo(x, y + math.sin(angle) * waveHeight);
    }
    path.lineTo(size.width, size.height);
    path.lineTo(0, size.height);
    path.close();

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant WavePainter oldDelegate) {
    return oldDelegate.progress != progress || oldDelegate.waveAnimation != waveAnimation;
  }
}

