import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:http/http.dart' as http;
import '../models/models.dart';

class AIService {
  static String? geminiApiKey = const String.fromEnvironment('GEMINI_API_KEY').isNotEmpty
      ? const String.fromEnvironment('GEMINI_API_KEY')
      : null;

  static String? groqApiKey = const String.fromEnvironment('GROQ_API_KEY').isNotEmpty
      ? const String.fromEnvironment('GROQ_API_KEY')
      : null;

  static void setApiKey(String key) {
    if (key.startsWith('AIzaSy') || key.startsWith('AQ.')) {
      geminiApiKey = key;
    } else {
      groqApiKey = key;
    }
  }


  static Future<String> _callGroq(String prompt, {File? image, bool jsonMode = false}) async {
    final key = groqApiKey ?? "";
    final isXai = key.startsWith('xai-');
    final url = Uri.parse(isXai ? 'https://api.x.ai/v1/chat/completions' : 'https://api.groq.com/openai/v1/chat/completions');
    
    String modelName;
    if (image != null) {
      modelName = isXai ? 'grok-2-vision-1212' : 'meta-llama/llama-4-scout-17b-16e-instruct';
    } else {
      modelName = isXai ? 'grok-beta' : 'llama-3.3-70b-versatile';
    }

    dynamic contentPayload;
    if (image != null) {
      try {
        final imageBytes = await image.readAsBytes();
        final base64Image = base64Encode(imageBytes);
        final mimeType = image.path.endsWith('.png') ? 'image/png' : 'image/jpeg';
        contentPayload = [
          {
            'type': 'text',
            'text': prompt,
          },
          {
            'type': 'image_url',
            'image_url': {
              'url': 'data:$mimeType;base64,$base64Image',
            }
          }
        ];
      } catch (e) {
        contentPayload = prompt;
      }
    } else {
      contentPayload = prompt;
    }

    final Map<String, dynamic> bodyPayload = {
      'model': modelName,
      'messages': [
        {'role': 'user', 'content': contentPayload}
      ],
      'temperature': 0.2,
    };

    if (jsonMode) {
      bodyPayload['response_format'] = {'type': 'json_object'};
    }

    final response = await http.post(
      url,
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $key',
      },
      body: jsonEncode(bodyPayload),
    );

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      final content = data['choices'][0]['message']['content'] as String? ?? '{}';
      return _cleanJson(content);
    } else {
      throw Exception('API Error: ${response.statusCode} - ${response.body}');
    }
  }

  static Future<String> _callAI(String prompt, {File? image, bool isAllergy = false, bool jsonMode = false}) async {
    return _callGroq(prompt, image: image, jsonMode: jsonMode);
  }

  // Strip markdown formatting fences if returned by chat completion endpoints
  static String _cleanJson(String text) {
    var cleaned = text.trim();
    if (cleaned.startsWith('```')) {
      final start = cleaned.indexOf('\n');
      final end = cleaned.lastIndexOf('```');
      if (start != -1 && end != -1 && end > start) {
        cleaned = cleaned.substring(start, end).trim();
      }
    }
    // Also remove any leading 'json' keyword if it exists
    if (cleaned.toLowerCase().startsWith('json')) {
      cleaned = cleaned.substring(4).trim();
    }
    return cleaned;
  }

  // AI Visual Plate Scanner
  static Future<MealLog> scanPlate(String imagePath, {String? imageUrl}) async {
    try {
      final prompt = "Analyze this baby's food plate. Estimate all ingredients along with their portion size/quantity in BOTH metric units (grams (g) or milliliters (ml)) and customary units (cups, tablespoons (tbsp) or teaspoons (tsp)) in parentheses, like '50g (1/4 cup) sweet potato puree' or '15g (1 tbsp) mashed banana' by guessing the portion sizes from the image. Also estimate the texture and baby nutrition (calories, protein, carbs, fat, iron) based on these portion sizes. Respond strictly in valid JSON format matching schema: {\"title\": \"String\", \"ingredients\": [\"String\"], \"texture\": \"String\", \"nutrients\": {\"calories\": 120.0, \"protein\": 3.5, \"carbs\": 18.0, \"fat\": 2.0, \"iron\": 1.2}}";
      final responseText = await _callAI(prompt, image: File(imagePath), jsonMode: true);
      final Map<String, dynamic> data = jsonDecode(responseText);
      return MealLog(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        title: data['title'] ?? 'Scanned Meal',
        dateTime: DateTime.now(),
        ingredients: List<String>.from(data['ingredients'] ?? ['Pureed Vegetables']),
        texture: data['texture'] ?? 'Pureed',
        acceptance: 'Neutral',
        nutrients: Map<String, double>.from((data['nutrients'] ?? {
          'calories': 120.0,
          'protein': 3.5,
          'carbs': 18.0,
          'fat': 2.0,
          'iron': 1.2,
        }).map((k, v) => MapEntry(k, (v as num).toDouble()))),
        imageUrl: imageUrl ?? imagePath,
      );
    } catch (e) {
      final mock = _getMockScannedMeal();
      return MealLog(
        id: mock.id,
        title: mock.title,
        dateTime: mock.dateTime,
        ingredients: mock.ingredients,
        texture: mock.texture,
        acceptance: mock.acceptance,
        nutrients: mock.nutrients,
        imageUrl: imageUrl ?? imagePath,
      );
    }
  }

  // AI-Powered Natural Language Meal Logger
  static Future<MealLog> parseMealText(String text) async {
    try {
      final prompt = "Parse this baby meal description: '$text'. Extract information as strictly valid JSON matching schema: "
          "{\"title\": \"String\", \"ingredients\": [\"String\"], \"texture\": \"String\", \"nutrients\": {\"calories\": 150.0, \"protein\": 4.0, \"carbs\": 22.0, \"fat\": 3.0, \"iron\": 1.5}}";
      final responseText = await _callAI(prompt, jsonMode: true);
      final Map<String, dynamic> data = jsonDecode(responseText);
      return MealLog(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        title: data['title'] ?? 'Parsed Meal',
        dateTime: DateTime.now(),
        ingredients: List<String>.from(data['ingredients'] ?? ['Custom Food']),
        texture: data['texture'] ?? 'Mashed',
        acceptance: 'Neutral',
        nutrients: Map<String, double>.from((data['nutrients'] ?? {
          'calories': 150.0,
          'protein': 4.0,
          'carbs': 22.0,
          'fat': 3.0,
          'iron': 1.5,
        }).map((k, v) => MapEntry(k, (v as num).toDouble()))),
      );
    } catch (e) {
      return _getMockParsedMeal(text);
    }
  }

  // Symptom Allergy Correlation engine
  static Future<Map<String, dynamic>> correlateAllergies({
    required List<MealLog> meals,
    required List<SymptomLog> symptoms,
  }) async {
    if (symptoms.isEmpty) {
      return {
        'status': 'No symptoms logged yet.',
        'riskLevel': 'Low',
        'suspectedIngredients': [],
        'recommendation': 'All clear! Continue introducing new foods one by one.'
      };
    }

    try {
      final mealsJson = meals.map((m) => {
        'title': m.title,
        'ingredients': m.ingredients,
        'time': m.dateTime.toIso8601String()
      }).toList();
      final symptomsJson = symptoms.map((s) => {
        'type': s.type,
        'severity': s.severity,
        'time': s.dateTime.toIso8601String(),
        'notes': s.notes
      }).toList();

      final prompt = "Identify food allergens from these logs: "
          "Meals: ${jsonEncode(mealsJson)}. "
          "Symptoms: ${jsonEncode(symptomsJson)}. "
          "Respond strictly in valid JSON format matching schema: {\"status\": \"String\", \"riskLevel\": \"High/Medium/Low\", \"suspectedIngredients\": [\"String\"], \"recommendation\": \"String\"}";

      final responseText = await _callAI(prompt, isAllergy: true, jsonMode: true);
      return jsonDecode(responseText);
    } catch (e) {
      // Fallback to offline heuristics
      final suspected = <String>[];
      String level = 'Low';
      String recommendation = 'No significant correlation found. Keep monitoring and log any subsequent reactions.';

      bool hasDairy = false;
      bool hasEgg = false;
      bool hasWheat = false;
      bool hasNuts = false;

      for (var m in meals) {
        for (var ing in m.ingredients) {
          final lower = ing.toLowerCase();
          if (lower.contains('milk') || lower.contains('yogurt') || lower.contains('cheese') || lower.contains('butter')) hasDairy = true;
          if (lower.contains('egg')) hasEgg = true;
          if (lower.contains('wheat') || lower.contains('bread') || lower.contains('flour') || lower.contains('pasta')) hasWheat = true;
          if (lower.contains('peanut') || lower.contains('almond') || lower.contains('nut')) hasNuts = true;
        }
      }

      for (var sym in symptoms) {
        if (sym.type == 'Skin Rash' || sym.type == 'Spit-up' || sym.type == 'Colic') {
          if (hasDairy) suspected.add('Cow\'s Milk / Dairy');
          if (hasEgg) suspected.add('Egg Whites');
          if (hasWheat) suspected.add('Wheat (Gluten)');
          if (hasNuts) suspected.add('Peanut/Tree Nuts');
        }
      }

      if (suspected.isNotEmpty) {
        level = symptoms.any((s) => s.severity == 'Severe') ? 'High' : 'Medium';
        recommendation = "Noticeable pattern matches between symptom logs and recently ingested: ${suspected.join(', ')}. "
            "Consider eliminating these ingredients for 7-14 days and consult your pediatrician.";
      }

      return {
        'status': suspected.isEmpty ? 'No strong allergen patterns found.' : 'Allergen correlation identified.',
        'riskLevel': level,
        'suspectedIngredients': suspected.toSet().toList(),
        'recommendation': recommendation
      };
    }
  }

  // Smart AI Recipe Builder using Pantry Ingredients
  static Future<Recipe> generateRecipe({
    required List<String> availableIngredients,
    required String targetTexture,
    required int babyAgeMonths,
  }) async {
    try {
      final prompt = "Generate a baby recipe for age $babyAgeMonths months. "
          "Ingredients available: ${availableIngredients.join(', ')}. "
          "Target texture: $targetTexture. "
          "Respond strictly in JSON format matching the schema exactly: {\"title\": \"String\", \"duration\": \"String\", \"difficulty\": \"Easy/Medium\", \"ingredients\": [\"String\"], \"steps\": [\"String\"], \"textureGuideline\": \"String\", \"nutrients\": {\"calories\": 120.0, \"protein\": 3.5, \"carbs\": 18.0, \"fat\": 2.0, \"iron\": 1.2}}. Do not include any other markdown, explanation, or conversational text outside of the JSON block.";
      final responseText = await _callAI(prompt, jsonMode: true);
      final Map<String, dynamic> data = jsonDecode(responseText);
      return Recipe(
        title: data['title'] ?? 'AI Baby Blend',
        duration: data['duration'] ?? '15 mins',
        difficulty: data['difficulty'] ?? 'Easy',
        ingredients: List<String>.from(data['ingredients'] ?? availableIngredients),
        steps: List<String>.from(data['steps'] ?? ['Steam the ingredients.', 'Mash to target consistency.']),
        textureGuideline: data['textureGuideline'] ?? 'Smooth and appropriate for baby.',
        nutrients: Map<String, double>.from((data['nutrients'] ?? {
          'calories': 140.0,
          'protein': 3.0,
          'carbs': 20.0,
          'fat': 2.5,
          'iron': 1.0,
        }).map((k, v) => MapEntry(k, (v as num).toDouble()))),
      );
    } catch (e) {
      print("Error generating recipe: $e");
      return Recipe(
        title: 'AI Smart Mash: ${availableIngredients.take(2).join(' & ')} Combo',
        duration: '10 mins',
        difficulty: 'Easy',
        ingredients: [...availableIngredients.take(3), 'Breastmilk or Formula (for blending)'],
        steps: [
          'Wash, peel, and chop the solid ingredients into small, age-appropriate chunks.',
          'Steam for 6-8 minutes until fork-tender to retain essential micronutrients.',
          'Puree or mash with a splash of breastmilk/formula to achieve the requested $targetTexture consistency.',
          'Allow to cool fully. Test temperature on your inner wrist before serving.'
        ],
        textureGuideline: 'Texture adjusted for $babyAgeMonths Months: $targetTexture.',
        nutrients: {
          'calories': 95.0,
          'protein': 2.1,
          'carbs': 16.5,
          'fat': 1.8,
          'iron': 0.8,
        },
      );
    }
  }

  // Smart Recipe Generation from free-text instructions
  static Future<Recipe> generateRecipeFromText({
    required String promptText,
    required String targetTexture,
    required int babyAgeMonths,
  }) async {
    try {
      final prompt = "Generate a baby recipe for age $babyAgeMonths months. "
          "Parent instruction/prompt: '$promptText'. "
          "Target texture: $targetTexture. "
          "Respond strictly in JSON format matching the schema exactly: {\"title\": \"String\", \"duration\": \"String\", \"difficulty\": \"Easy/Medium\", \"ingredients\": [\"String\"], \"steps\": [\"String\"], \"textureGuideline\": \"String\", \"nutrients\": {\"calories\": 120.0, \"protein\": 3.5, \"carbs\": 18.0, \"fat\": 2.0, \"iron\": 1.2}}. Do not include any other markdown, explanation, or conversational text outside of the JSON block.";
      final responseText = await _callAI(prompt, jsonMode: true);
      final Map<String, dynamic> data = jsonDecode(responseText);
      return Recipe(
        title: data['title'] ?? 'AI Custom Baby Blend',
        duration: data['duration'] ?? '15 mins',
        difficulty: data['difficulty'] ?? 'Easy',
        ingredients: List<String>.from(data['ingredients'] ?? []),
        steps: List<String>.from(data['steps'] ?? ['Steam the ingredients.', 'Mash to target consistency.']),
        textureGuideline: data['textureGuideline'] ?? 'Smooth and appropriate for baby.',
        nutrients: Map<String, double>.from((data['nutrients'] ?? {
          'calories': 130.0,
          'protein': 3.0,
          'carbs': 18.0,
          'fat': 2.0,
          'iron': 1.0,
        }).map((k, v) => MapEntry(k, (v as num).toDouble()))),
      );
    } catch (e) {
      print("Error generating recipe from text: $e");
      return Recipe(
        title: 'Custom AI Mash',
        duration: '15 mins',
        difficulty: 'Easy',
        ingredients: ['Custom Ingredients'],
        steps: ['Prepare and blend to $targetTexture consistency.'],
        textureGuideline: 'Texture adjusted for $babyAgeMonths Months: $targetTexture.',
        nutrients: const {
          'calories': 100.0,
          'protein': 2.0,
          'carbs': 18.0,
          'fat': 2.0,
          'iron': 0.8,
        },
      );
    }
  }

  // Smart Recipe Adjustment Chat
  static Future<Recipe> adjustRecipe({
    required Recipe currentRecipe,
    required String adjustmentInstructions,
    required int babyAgeMonths,
  }) async {
    try {
      final prompt = "The parent wants to adjust this baby recipe: '${currentRecipe.title}'.\n"
          "Current Ingredients: ${currentRecipe.ingredients.join(', ')}.\n"
          "Current Steps: ${currentRecipe.steps.join('\n')}.\n"
          "Current Texture Guideline: ${currentRecipe.textureGuideline}.\n"
          "Adjustment requested: '$adjustmentInstructions'.\n"
          "Respond strictly in JSON format matching the schema exactly: {\"title\": \"String\", \"duration\": \"String\", \"difficulty\": \"Easy/Medium\", \"ingredients\": [\"String\"], \"steps\": [\"String\"], \"textureGuideline\": \"String\", \"nutrients\": {\"calories\": 120.0, \"protein\": 3.5, \"carbs\": 18.0, \"fat\": 2.0, \"iron\": 1.2}}. Do not include any other markdown, explanation, or conversational text outside of the JSON block.";
      final responseText = await _callAI(prompt, jsonMode: true);
      final Map<String, dynamic> data = jsonDecode(responseText);
      return Recipe(
        title: data['title'] ?? currentRecipe.title,
        duration: data['duration'] ?? currentRecipe.duration,
        difficulty: data['difficulty'] ?? currentRecipe.difficulty,
        ingredients: List<String>.from(data['ingredients'] ?? currentRecipe.ingredients),
        steps: List<String>.from(data['steps'] ?? currentRecipe.steps),
        textureGuideline: data['textureGuideline'] ?? currentRecipe.textureGuideline,
        nutrients: Map<String, double>.from((data['nutrients'] ?? currentRecipe.nutrients).map((k, v) => MapEntry(k, (v as num).toDouble()))),
      );
    } catch (e) {
      print("Error adjusting recipe: $e");
      return currentRecipe;
    }
  }

  // Smart Planned Meal Adjustment Chat
  static Future<PlannedMeal> adjustPlannedMeal({
    required PlannedMeal currentMeal,
    required String request,
    required int babyAgeMonths,
    String countryCode = 'US',
  }) async {
    try {
      final unitInstruction = "Each ingredient in the ingredients array must include its quantity/amount in BOTH metric units (grams (g) or milliliters (ml)) and customary units (cups, tablespoons (tbsp) or teaspoons (tsp)) in parentheses, like '50g (1/4 cup) mashed banana' or '15g (1 tbsp) infant cereal'.";
      
      final prompt = "The parent wants to change a planned baby meal because they don't have the ingredients or want a change.\n"
          "Current Planned Meal: '${currentMeal.title}'.\n"
          "Current Ingredients: ${currentMeal.ingredients.join(', ')}.\n"
          "Parent change request: '$request'.\n"
          "Baby age: $babyAgeMonths months.\n"
          "Respond strictly in JSON format matching the schema: {\"title\": \"String\", \"ingredients\": [\"String\"], \"texture\": \"String\", \"nutrients\": {\"calories\": 120.0, \"protein\": 3.5, \"carbs\": 18.0, \"fat\": 2.0, \"iron\": 1.2}, \"suggestionReason\": \"String\"}. "
          "Note: $unitInstruction Do not include any other markdown or conversational text.";
      final responseText = await _callAI(prompt, jsonMode: true);
      final Map<String, dynamic> data = jsonDecode(responseText);
      return PlannedMeal(
        id: currentMeal.id,
        title: data['title'] ?? currentMeal.title,
        timeOfDay: currentMeal.timeOfDay,
        ingredients: List<String>.from(data['ingredients'] ?? currentMeal.ingredients),
        texture: data['texture'] ?? currentMeal.texture,
        nutrients: Map<String, double>.from((data['nutrients'] ?? currentMeal.nutrients).map((k, v) => MapEntry(k, (v as num).toDouble()))),
        isCompleted: false,
        isRefused: false,
        suggestionReason: data['suggestionReason'] ?? 'Adjusted based on your request.',
      );
    } catch (e) {
      print("Error adjusting planned meal: $e");
      return currentMeal;
    }
  }

  // Refusal Adaptation - Smart adjustment loop
  static Future<PlannedMeal> adaptRefusedMeal({
    required PlannedMeal refusedMeal,
    required List<String> refusalReasons,
    required List<String> pantryIngredients,
    String countryCode = 'US',
  }) async {
    try {
      final unitInstruction = "Each ingredient in the ingredients array must include its quantity/amount in BOTH metric units (grams (g) or milliliters (ml)) and customary units (cups, tablespoons (tbsp) or teaspoons (tsp)) in parentheses, like '50g (1/4 cup) avocado' or '40ml (3 tbsp) puree'.";

      final prompt = "The baby refused to eat: '${refusedMeal.title}' (Ingredients: ${refusedMeal.ingredients.join(', ')}). "
          "Reasons reported: ${refusalReasons.join(', ')}. "
          "Pantry ingredients: ${pantryIngredients.join(', ')}. "
          "Generate a customized backup meal plan item as strictly valid JSON matching schema: "
          "{\"title\": \"String\", \"ingredients\": [\"String\"], \"texture\": \"String\", \"nutrients\": {\"calories\": 110.0, \"protein\": 2.0, \"carbs\": 15.0, \"fat\": 4.0, \"iron\": 0.6}, \"suggestionReason\": \"String\"}. "
          "Note: $unitInstruction";
      final responseText = await _callAI(prompt, jsonMode: true);
      final Map<String, dynamic> data = jsonDecode(responseText);
      return PlannedMeal(
        id: refusedMeal.id,
        title: data['title'] ?? 'Backup Creamy Puree',
        timeOfDay: refusedMeal.timeOfDay,
        ingredients: List<String>.from(data['ingredients'] ?? ['Avocado', 'Banana']),
        texture: data['texture'] ?? 'Mashed',
        nutrients: Map<String, double>.from((data['nutrients'] ?? {
          'calories': 110.0,
          'protein': 2.0,
          'carbs': 15.0,
          'fat': 4.0,
          'iron': 0.6,
        }).map((k, v) => MapEntry(k, (v as num).toDouble()))),
        suggestionReason: data['suggestionReason'] ?? 'Swapped out refused textures/ingredients for a smoother alternative.',
      );
    } catch (e) {
      // Core Mock AI adaptation logic based on refusal patterns
      String newTitle = 'Sweet Banana Avocado Mash';
      List<String> newIng = ['Avocado', 'Banana'];
      String newTexture = 'Thick Puree';
      String reason = 'Swapped out refused textures/ingredients for a smoother alternative.';

      if (refusalReasons.contains('Texture was too chunky')) {
        newTitle = 'Double-Smooth Pear & Sweet Potato Puree';
        newIng = ['Pear', 'Sweet Potato', 'Formula'];
        newTexture = 'Thin Puree';
        reason = 'Adapted because baby rejected chunky textures. Re-blended with formula to smooth consistency.';
      } else if (refusalReasons.contains('Baby is teething / fussy')) {
        newTitle = 'Chilled Melon & Apple Sticks';
        newIng = ['Melon', 'Chilled Cucumber (skinless)'];
        newTexture = 'BLW / Finger Food';
        reason = 'Adapted for teething relief. Providing cold, soothing finger foods to massage sensitive gums.';
      } else if (refusalReasons.contains('Disliked flavor')) {
        newTitle = 'Mild Carrot & Pumpkin Velvet Puree';
        newIng = ['Carrot', 'Pumpkin'];
        newTexture = 'Thick Puree';
        reason = 'Flavor refusal detected. Adjusted to milder, naturally sweet root vegetables.';
      }

      return PlannedMeal(
        id: refusedMeal.id,
        title: newTitle,
        timeOfDay: refusedMeal.timeOfDay,
        ingredients: newIng,
        texture: newTexture,
        nutrients: {
          'calories': 115.0,
          'protein': 1.8,
          'carbs': 18.0,
          'fat': 3.5,
          'iron': 0.9,
        },
        suggestionReason: reason,
      );
    }
  }

  // Find out allergy using AI symptom diagnosis
  static Future<Map<String, dynamic>> findOutAllergy(String explanation) async {
    try {
      final prompt = "A parent is describing symptoms/reactions of their baby: '$explanation'. "
          "Analyze this and identify the most likely food allergy/sensitivity, key symptoms matching it, risk level (High/Medium/Low), and a medical advice disclaimer. "
          "Respond strictly in JSON format matching schema: {\"allergyName\": \"String\", \"confidence\": \"String\", \"rationale\": \"String\", \"precautions\": [\"String\"]}";
      final responseText = await _callAI(prompt, isAllergy: true, jsonMode: true);
      return jsonDecode(responseText);
    } catch (e) {
      return _getMockAllergyAnalysis(explanation);
    }
  }

  static Map<String, dynamic> _getMockAllergyAnalysis(String explanation) {
    final lower = explanation.toLowerCase();
    String allergyName = 'Undetermined Food Sensitivity';
    String confidence = 'Low';
    String rationale = 'The symptoms described do not immediately correlate with a single classic top-8 allergen. Monitor food intake closely.';
    List<String> precautions = [
      'Keep a detailed food & symptom journal.',
      'Introduce single-ingredient foods slowly (spaced 3-5 days apart).',
      'Consult your pediatrician for allergy testing.'
    ];

    if (lower.contains('milk') || lower.contains('cheese') || lower.contains('yogurt') || lower.contains('butter') || lower.contains('formula')) {
      allergyName = "Cow's Milk Protein Allergy (CMPA)";
      confidence = 'High';
      rationale = 'The baby shows reactions consistent with cow\'s milk protein exposure (CMPA), one of the most common infant allergies.';
      precautions = [
        'Avoid all cow\'s milk-based dairy products.',
        'If formula feeding, consult your pediatrician about extensively hydrolyzed formula.',
        'Check processed food labels for casein, whey, or curds.'
      ];
    } else if (lower.contains('egg')) {
      allergyName = 'Egg White Allergy';
      confidence = 'High';
      rationale = 'Exposure to eggs has triggered symptoms. Egg proteins (especially in the white) are highly allergenic for infants.';
      precautions = [
        'Eliminate whole eggs and foods containing baked eggs.',
        'Check labels for albumin, globulin, lecithin, or lysozyme.',
        'Many children outgrow egg allergies by age 5; consult a doctor for future reintroduction.'
      ];
    } else if (lower.contains('peanut') || lower.contains('nut')) {
      allergyName = 'Peanut / Tree Nut Allergy';
      confidence = 'High';
      rationale = 'The symptoms correspond with a potential nut exposure reaction. Tree nut and peanut allergies can produce severe IgE-mediated responses.';
      precautions = [
        'Strictly avoid peanuts, peanut butter, and all tree nuts.',
        'Ensure no cross-contamination in kitchen utensils or shared surfaces.',
        'Consult an allergist immediately to discuss emergency auto-injectors (Epipen).'
      ];
    } else if (lower.contains('wheat') || lower.contains('bread') || lower.contains('gluten') || lower.contains('pasta')) {
      allergyName = 'Wheat / Gluten Sensitivity';
      confidence = 'Medium';
      rationale = 'The symptoms suggest a sensitivity to wheat-based foods, which may indicate wheat allergy or non-celiac gluten sensitivity.';
      precautions = [
        'Avoid wheat flour, semolina, spelt, and standard pasta/bread.',
        'Substitute with gluten-free grains such as rice, quinoa, and oats.',
        'Read ingredient labels carefully for wheat derivatives.'
      ];
    } else if (lower.contains('soy') || lower.contains('tofu') || lower.contains('edamame')) {
      allergyName = 'Soy Allergy';
      confidence = 'Medium';
      rationale = 'The baby responded to soy or soy derivatives. Soy is a common infant allergen and is often found in processed foods.';
      precautions = [
        'Avoid tofu, edamame, soy milk, and soy sauce.',
        'Look out for soybean oil and soy lecithin (though some babies tolerate these).',
        'Read processed food labels carefully.'
      ];
    } else if (lower.contains('fish') || lower.contains('shrimp') || lower.contains('shellfish') || lower.contains('crab') || lower.contains('seafood')) {
      allergyName = 'Seafood / Shellfish Allergy';
      confidence = 'High';
      rationale = 'The reaction linked to seafood exposure suggests a fish or crustacean allergy, which is typically lifelong and can be severe.';
      precautions = [
        'Eliminate all fish and shellfish from the baby\'s diet.',
        'Beware of fish sauce or seafood flavorings in Asian-style recipes.',
        'Cook seafood separately to avoid airborne or surface contamination.'
      ];
    }

    return {
      'allergyName': allergyName,
      'confidence': confidence,
      'rationale': rationale,
      'precautions': precautions,
    };
  }

  // Mock scan generators
  static MealLog _getMockScannedMeal() {
    final list = [
      MealLog(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        title: 'Mixed Berries Oatmeal Blend',
        dateTime: DateTime.now(),
        ingredients: ['Oats', 'Blueberries', 'Raspberries', 'Breastmilk'],
        texture: 'Thick Puree',
        acceptance: 'Neutral',
        nutrients: const {'calories': 135, 'protein': 4.2, 'carbs': 24, 'fat': 2.5, 'iron': 1.8},
      ),
      MealLog(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        title: 'Steamed Sweet Potato & Broccoli Mash',
        dateTime: DateTime.now(),
        ingredients: ['Sweet Potato', 'Broccoli Florets', 'Olive Oil'],
        texture: 'Mashed',
        acceptance: 'Neutral',
        nutrients: const {'calories': 110, 'protein': 2.8, 'carbs': 19, 'fat': 3.0, 'iron': 1.1},
      )
    ];
    return list[Random().nextInt(list.length)];
  }

  static MealLog _getMockParsedMeal(String text) {
    return MealLog(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      title: text.length > 25 ? '${text.substring(0, 22)}...' : text,
      dateTime: DateTime.now(),
      ingredients: text.split(' ').where((w) => w.length > 3).toList(),
      texture: 'Mashed',
      acceptance: 'Neutral',
      nutrients: const {'calories': 125.0, 'protein': 3.2, 'carbs': 20.5, 'fat': 2.1, 'iron': 1.3},
    );
  }

  // Interactive conversational chat with vision support for allergies
  static Future<String> chatAllergy({
    required List<Map<String, dynamic>> history,
    File? image,
  }) async {
    final key = groqApiKey ?? "";
    if (key.isEmpty) {
      throw Exception("Groq/xAI API key is empty");
    }

    final isXai = key.startsWith('xai-');
    final url = Uri.parse(isXai ? 'https://api.x.ai/v1/chat/completions' : 'https://api.groq.com/openai/v1/chat/completions');
    
    bool hasAnyImage = image != null;
    if (!hasAnyImage) {
      for (var msg in history) {
        if (msg['imageUrl'] != null && msg['imageUrl'].toString().isNotEmpty) {
          hasAnyImage = true;
          break;
        }
      }
    }

    String modelName;
    if (hasAnyImage) {
      modelName = isXai ? 'grok-2-vision-1212' : 'meta-llama/llama-4-scout-17b-16e-instruct';
    } else {
      modelName = isXai ? 'grok-beta' : 'llama-3.3-70b-versatile';
    }

    final systemInstruction = "You are NuBaby's Expert Pediatric Allergy AI Assistant.\n"
        "Help the parent diagnose baby food allergies, understand symptoms, suggest potential cures or next steps, and provide safety guidelines.\n"
        "Keep answers reassuring, clear, and action-oriented.\n"
        "At the end of your response, if you suspect a specific food allergy (e.g. Milk, Peanut, Egg, Wheat, Soy, Fish, Shellfish, Sesame), you MUST output exactly: [SUSPECTED_ALLERGY: Allergy Name]";

    final List<Map<String, dynamic>> messages = [
      {'role': 'system', 'content': systemInstruction}
    ];

    // Add conversation history
    for (int i = 0; i < history.length; i++) {
      final msg = history[i];
      final role = msg['role'] == 'user' ? 'user' : 'assistant';
      final content = msg['content'] ?? '';
      final imageUrl = msg['imageUrl'];

      if (imageUrl != null && imageUrl.toString().isNotEmpty) {
        final imgUrlStr = imageUrl.toString();
        if (imgUrlStr.startsWith('http://') || imgUrlStr.startsWith('https://')) {
          try {
            final res = await http.get(Uri.parse(imgUrlStr));
            if (res.statusCode == 200) {
              final base64Image = base64Encode(res.bodyBytes);
              final mimeType = imgUrlStr.endsWith('.png') ? 'image/png' : 'image/jpeg';
              messages.add({
                'role': role,
                'content': [
                  {
                    'type': 'text',
                    'text': content,
                  },
                  {
                    'type': 'image_url',
                    'image_url': {
                      'url': 'data:$mimeType;base64,$base64Image',
                    }
                  }
                ]
              });
            } else {
              messages.add({
                'role': role,
                'content': content,
              });
            }
          } catch (e) {
            messages.add({
              'role': role,
              'content': content,
            });
          }
        } else {
          // Local path image
          try {
            final file = File(imgUrlStr);
            if (await file.exists()) {
              final imageBytes = await file.readAsBytes();
              final base64Image = base64Encode(imageBytes);
              final mimeType = imgUrlStr.endsWith('.png') ? 'image/png' : 'image/jpeg';
              messages.add({
                'role': role,
                'content': [
                  {
                    'type': 'text',
                    'text': content,
                  },
                  {
                    'type': 'image_url',
                    'image_url': {
                      'url': 'data:$mimeType;base64,$base64Image',
                    }
                  }
                ]
              });
            } else {
              messages.add({
                'role': role,
                'content': content,
              });
            }
          } catch (e) {
            messages.add({
              'role': role,
              'content': content,
            });
          }
        }
      } else {
        // If there's an image parameter passed specifically for the last message
        if (i == history.length - 1 && image != null) {
          try {
            final imageBytes = await image.readAsBytes();
            final base64Image = base64Encode(imageBytes);
            final mimeType = image.path.endsWith('.png') ? 'image/png' : 'image/jpeg';
            
            messages.add({
              'role': role,
              'content': [
                {
                  'type': 'text',
                  'text': content,
                },
                {
                  'type': 'image_url',
                  'image_url': {
                    'url': 'data:$mimeType;base64,$base64Image',
                  }
                }
              ]
            });
          } catch (e) {
            messages.add({
              'role': role,
              'content': "$content\n(Note: Parent uploaded an image which failed to load: $e)",
            });
          }
        } else {
          messages.add({
            'role': role,
            'content': content,
          });
        }
      }
    }

    final response = await http.post(
      url,
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $key',
      },
      body: jsonEncode({
        'model': modelName,
        'messages': messages,
        'temperature': 0.3,
      }),
    );

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      return data['choices'][0]['message']['content'] as String? ?? 'I could not analyze the request.';
    } else {
      throw Exception('API Error: ${response.statusCode} - ${response.body}');
    }
  }

  // AI Powered Pediatric Meal Planner generator
  static Future<List<PlannedMeal>> generatePlan({
    required double weightKg,
    required double heightCm,
    required int ageMonths,
    required List<String> symptoms,
    required List<String> allergies,
    String countryCode = 'US',
    double? targetCalories,
    double? targetProtein,
    double? targetCarbs,
    double? targetFat,
    double? targetIron,
  }) async {
    try {
      final unitInstruction = "Each item in the ingredients array MUST include its quantity/amount in BOTH metric units (grams (g) or milliliters (ml)) and customary units (cups, tablespoons (tbsp) or teaspoons (tsp)) in parentheses, like '100g (1/2 cup) Apple Puree' or '15g (1 tbsp) Rice Cereal'.";

      final prompt = "Generate a customized daily feeding plan for a baby. "
          "Baby Profile:\n"
          "- Age: $ageMonths Months\n"
          "- Weight: $weightKg kg\n"
          "- Height: $heightCm cm\n"
          "- Active Allergies/Avoid List: ${allergies.join(', ')}\n"
          "- Recent symptoms: ${symptoms.join(', ')}\n\n"
          "Minimum Daily Nutritional Target Needs (RDA) for this child's age & profile:\n"
          "- Calories: ${targetCalories?.toStringAsFixed(1) ?? '800'} kcal\n"
          "- Protein: ${targetProtein?.toStringAsFixed(1) ?? '11'} g\n"
          "- Carbs: ${targetCarbs?.toStringAsFixed(1) ?? '95'} g\n"
          "- Fat: ${targetFat?.toStringAsFixed(1) ?? '30'} g\n"
          "- Iron: ${targetIron?.toStringAsFixed(1) ?? '11'} mg\n\n"
          "Generate exactly 4 meals: Breakfast, Lunch, Dinner, and a Snack. "
          "The daily feeding plan must contain the minimum amount of calories and nutrients required per day, distributing them appropriately among the 4 meals so that their cumulative sum meets the baby's minimum daily targets. "
          "CRITICAL MATHEMATICAL CONSTRAINT: The mathematical sum of each nutrient (calories, protein, carbs, fat, iron) across all 4 generated meals MUST BE EXACTLY EQUAL to the Daily Nutritional Target Needs (RDA) guidelines listed above. For example, if the target is 800.0 Calories, 11.0g Protein, 95.0g Carbs, 30.0g Fat, and 11.0mg Iron, the sum of those nutrients across the 4 generated meals must add up to exactly 800.0, 11.0, 95.0, 30.0, and 11.0 respectively. Carefully adjust the portion sizes in the ingredients array and the corresponding meal nutrient estimates to achieve this exact mathematical equality. "
          "Make sure ingredients are age-appropriate, strictly avoid all items in the allergies/avoid list, and specify EXACT quantities. "
          "Respond strictly in JSON format matching the schema exactly: "
          "[{\"title\": \"String\", \"timeOfDay\": \"Breakfast/Lunch/Dinner/Snack\", \"ingredients\": [\"String\"], \"texture\": \"String\", \"nutrients\": {\"calories\": 120.0, \"protein\": 3.5, \"carbs\": 18.0, \"fat\": 2.0, \"iron\": 1.2}, \"suggestionReason\": \"String\"}]. "
          "Note: $unitInstruction "
          "Do not include any other markdown, explanation, or conversational text outside of the JSON block.";
      
      final responseText = await _callAI(prompt, jsonMode: true);
      final List<dynamic> dataList = jsonDecode(responseText);
      
      return dataList.map((data) {
        return PlannedMeal(
          id: '',
          title: data['title'] ?? 'AI Suggestion',
          timeOfDay: data['timeOfDay'] ?? 'Meal',
          ingredients: List<String>.from(data['ingredients'] ?? []),
          texture: data['texture'] ?? 'Adapted consistency',
          nutrients: Map<String, double>.from((data['nutrients'] ?? {
            'calories': 120.0,
            'protein': 3.5,
            'carbs': 18.0,
            'fat': 2.0,
            'iron': 1.2,
          }).map((k, v) => MapEntry(k, (v as num).toDouble()))),
          suggestionReason: data['suggestionReason'] ?? 'Adapted to age and condition.',
        );
      }).toList();
    } catch (e) {
      print("Error generating plan: $e");
      final tc = targetCalories ?? 800.0;
      final tp = targetProtein ?? 11.0;
      final tca = targetCarbs ?? 95.0;
      final tf = targetFat ?? 30.0;
      final ti = targetIron ?? 11.0;

      // Distribute mathematically so that they sum up to EXACTLY 100% of targets
      // Breakfast: 30%, Lunch: 35%, Snack: 10%, Dinner: 25%
      return [
        PlannedMeal(
          id: '',
          title: 'Baby Apple & Rice Cereal',
          timeOfDay: 'Breakfast',
          ingredients: [
            '${(100 * (tc / 375)).round()}g (1/2 cup) Apple Puree',
            '${(15 * (tc / 375)).round()}g (2 tbsp) Rice Cereal'
          ],
          texture: 'Smooth Puree',
          nutrients: {
            'calories': tc * 0.30,
            'protein': tp * 0.30,
            'carbs': tca * 0.30,
            'fat': tf * 0.30,
            'iron': ti * 0.30,
          },
          suggestionReason: 'Mild and allergen-free, easy to digest.',
        ),
        PlannedMeal(
          id: '',
          title: 'Carrot and Sweet Potato Velvet',
          timeOfDay: 'Lunch',
          ingredients: [
            '${(75 * (tc / 375)).round()}g (1/2 cup) Carrot',
            '${(50 * (tc / 375)).round()}g (1/4 cup) Sweet Potato'
          ],
          texture: 'Thin Puree',
          nutrients: {
            'calories': tc * 0.35,
            'protein': tp * 0.35,
            'carbs': tca * 0.35,
            'fat': tf * 0.35,
            'iron': ti * 0.35,
          },
          suggestionReason: 'Rich in vitamin A and gentle on the stomach.',
        ),
        PlannedMeal(
          id: '',
          title: 'Chilled Banana Mash',
          timeOfDay: 'Snack',
          ingredients: [
            '${(60 * (tc / 375)).round()}g (1/2) Banana'
          ],
          texture: 'Smooth Mash',
          nutrients: {
            'calories': tc * 0.10,
            'protein': tp * 0.10,
            'carbs': tca * 0.10,
            'fat': tf * 0.10,
            'iron': ti * 0.10,
          },
          suggestionReason: 'Fast energy and rich in potassium.',
        ),
        PlannedMeal(
          id: '',
          title: 'Steamed Pea Velvet Puree',
          timeOfDay: 'Dinner',
          ingredients: [
            '${(50 * (tc / 375)).round()}g (1/3 cup) Peas'
          ],
          texture: 'Thin Puree',
          nutrients: {
            'calories': tc * 0.25,
            'protein': tp * 0.25,
            'carbs': tca * 0.25,
            'fat': tf * 0.25,
            'iron': ti * 0.25,
          },
          suggestionReason: 'Provides protein and gentle fiber before sleep.',
        ),
      ];
    }
  }

  static Future<List<String>> generateRecipeSteps(String title, List<String> ingredients) async {
    try {
      final prompt = "Provide a simple 4-step preparation recipe to make '$title' for a baby using ingredients: ${ingredients.join(', ')}. "
          "Respond strictly in valid JSON format matching schema: [\"Step 1 description\", \"Step 2 description\", \"Step 3 description\", \"Step 4 description\"]. Do not include markdown formatting or conversational text outside the JSON block.";
      final responseText = await _callAI(prompt, jsonMode: true);
      final List<dynamic> list = jsonDecode(responseText);
      return list.map((e) => e.toString()).toList();
    } catch (_) {
      return [
        "Wash and prepare the ingredients: ${ingredients.join(', ')}.",
        "Steam or boil the items until completely soft and safe for feeding.",
        "Mash or blend the mixture to age-appropriate texture.",
        "Test temperature and feed baby gently."
      ];
    }
  }

  static Future<String> generatePediatricInsights({
    required String babyName,
    required int ageMonths,
    required double weightKg,
    required double heightCm,
    required double bmi,
    required String bmiStatus,
    required List<String> skippedMeals,
  }) async {
    try {
      String skippedInfo = skippedMeals.isEmpty
          ? "No meals skipped today."
          : "The following meals were skipped/refused today: ${skippedMeals.join(', ')}.";

      final prompt = "You are a pediatric nutritionist and health advisor. Generate personalized, actionable daily pediatric insights for a child:\n"
          "- Child Name: $babyName\n"
          "- Age: $ageMonths months\n"
          "- Weight: $weightKg kg, Height: $heightCm cm\n"
          "- BMI: ${bmi.toStringAsFixed(1)} ($bmiStatus)\n"
          "- Skipped Meals Status: $skippedInfo\n\n"
          "Provide a concise, highly readable recommendation covering:\n"
          "1. Analysis of $babyName's BMI status ($bmiStatus) and how to track or maintain it correctly.\n"
          "2. Recommended food quantities (in grams/ml and customary units like spoons/cups in parentheses) for their age/BMI.\n"
          "3. Specific dishes and meal suggestions, including texture guidelines (e.g. puree, mashed, finger foods) and preparation advice (how to make/maintain it correct).\n"
          "4. If any meal is skipped, provide alternative suggestions (e.g. nutrient-dense backups to offer instead).\n\n"
          "Keep the output extremely structured, clear, and action-oriented for a parent. Do not use markdown headers, but use bullet points '•' and bold text for headings. Limit the response to 120 words total.";

      final responseText = await _callAI(prompt);
      return responseText.trim();
    } catch (e) {
      // Fallback silently if API fails
      return "";
    }
  }
}

