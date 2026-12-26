import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// App UI language. Lena and the practice content always stay German;
/// this only switches buttons, labels and explanations.
class Lang extends ValueNotifier<String> {
  static final Lang i = Lang._();
  Lang._() : super('de');

  bool get en => value == 'en';

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    value = p.getString('uiLang') ?? 'de';
  }

  Future<void> toggle() async {
    value = en ? 'de' : 'en';
    final p = await SharedPreferences.getInstance();
    await p.setString('uiLang', value);
  }
}

/// Picks the German or English UI text.
String L(String de, String en) => Lang.i.en ? en : de;

const _topicEn = {
  'daily_life': 'Daily life',
  'work': 'Work',
  'health_medical': 'Health & medicine',
  'shopping_money': 'Shopping & money',
  'travel_transport': 'Travel & transport',
  'housing': 'Housing',
  'food': 'Food',
  'social_feelings': 'Feelings & relationships',
  'bureaucracy': 'Officialdom',
  'education': 'Education',
  'media_tech': 'Media & tech',
  'nature_weather': 'Nature & weather',
  'time_numbers': 'Time & numbers',
  'function_words': 'Function words',
  'opinion_argument': 'Opinions & arguments',
};

const _categoryEn = {
  'medical': 'Health',
  'daily_life': 'Daily life',
  'work': 'Work',
  'housing': 'Housing',
  'bureaucracy': 'Officialdom',
  'shopping': 'Shopping',
  'travel': 'Travel',
  'social': 'Social',
  'opinion': 'Opinion',
  'functions': 'Useful phrases',
  'smalltalk': 'Small talk',
};

String? topicLabelOf(Map<String, String> de, String? key) => Lang.i.en ? (_topicEn[key] ?? de[key]) : de[key];
String? categoryLabelOf(Map<String, String> de, String? key) => Lang.i.en ? (_categoryEn[key] ?? de[key]) : de[key];

/// "EN" / "DE" pill that switches the whole app UI language.
class LangSwitch extends StatelessWidget {
  const LangSwitch({super.key});
  @override
  Widget build(BuildContext context) => Tooltip(
        message: Lang.i.en ? 'Auf Deutsch umschalten' : 'Switch the app to English',
        child: OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            shape: const StadiumBorder(),
          ),
          onPressed: Lang.i.toggle,
          icon: const Icon(Icons.translate, size: 16),
          label: Text(Lang.i.en ? 'Deutsch' : 'English', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
        ),
      );
}
