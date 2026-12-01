import 'package:flutter/material.dart';

import '../../_constant/theme/devcoop_text_style.dart';

class CatalogTouchKeyboard extends StatefulWidget {
  const CatalogTouchKeyboard({
    super.key,
    required this.text,
    required this.onChanged,
    required this.onDone,
  });

  final String text;
  final ValueChanged<String> onChanged;
  final VoidCallback onDone;

  @override
  State<CatalogTouchKeyboard> createState() => _CatalogTouchKeyboardState();
}

class _CatalogTouchKeyboardState extends State<CatalogTouchKeyboard> {
  static const _korean = ['ㅂㅈㄷㄱㅅㅛㅕㅑㅐㅔ', 'ㅁㄴㅇㄹㅎㅗㅓㅏㅣ', 'ㅋㅌㅊㅍㅠㅜㅡ'];
  static const _shifted = ['ㅃㅉㄸㄲㅆㅛㅕㅑㅒㅖ', 'ㅁㄴㅇㄹㅎㅗㅓㅏㅣ', 'ㅋㅌㅊㅍㅠㅜㅡ'];
  static const _english = ['qwertyuiop', 'asdfghjkl', 'zxcvbnm'];
  final _keys = <String>[];
  late String _prefix = widget.text;
  late String _lastInput = widget.text;
  bool _useKorean = true;
  bool _shift = false;

  @override
  void didUpdateWidget(CatalogTouchKeyboard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.text != _lastInput) {
      _prefix = _lastInput = widget.text;
      _keys.clear();
    }
  }

  void _edit(VoidCallback edit) {
    setState(edit);
    _lastInput = _prefix + _composeHangul(_keys);
    widget.onChanged(_lastInput);
  }

  void _backspace() {
    _edit(() {
      if (_keys.isNotEmpty) {
        _keys.removeLast();
      } else if (_prefix.isNotEmpty) {
        _prefix = _prefix.characters.skipLast(1).toString();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final rows = _useKorean
        ? (_shift ? _shifted : _korean)
        : (_shift ? _english.map((row) => row.toUpperCase()) : _english);
    final keyStyle = OutlinedButton.styleFrom(
      minimumSize: const Size(48, 60),
      backgroundColor: Colors.white,
      foregroundColor: Colors.black87,
      textStyle: DevCoopTextStyle.medium_20,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      padding: const EdgeInsets.symmetric(horizontal: 8),
    );
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 880),
        child: Column(
          children: [
            for (final row in ['1234567890', ...rows])
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final key in row.split(''))
                    SizedBox(
                      width: 72,
                      child: OutlinedButton(
                        style: keyStyle,
                        onPressed: () => _edit(() {
                          _keys.add(key);
                          _shift = false;
                        }),
                        child: Text(key),
                      ),
                    ),
                ],
              ),
            const SizedBox(height: 12),
            Wrap(
              alignment: WrapAlignment.center,
              runSpacing: 8,
              spacing: 8,
              children: [
                OutlinedButton(
                  style: keyStyle,
                  onPressed: () => setState(() {
                    _useKorean = !_useKorean;
                    _shift = false;
                  }),
                  child: Text(_useKorean ? '영문' : '한글'),
                ),
                OutlinedButton(
                  style: keyStyle,
                  onPressed: () => setState(() => _shift = !_shift),
                  child: Text(_shift ? 'Shift 켜짐' : 'Shift'),
                ),
                OutlinedButton(
                  style: keyStyle,
                  onPressed: () => _edit(() => _keys.add(' ')),
                  child: const Text('띄어쓰기'),
                ),
                OutlinedButton(
                  style: keyStyle,
                  onPressed: _backspace,
                  child: const Text('지우기'),
                ),
                OutlinedButton(
                  style: keyStyle,
                  onPressed: () => _edit(() {
                    _prefix = '';
                    _keys.clear();
                  }),
                  child: const Text('전체 지우기'),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(112, 60),
                    backgroundColor: const Color(0xFFFFC20C),
                    foregroundColor: Colors.black87,
                    textStyle: DevCoopTextStyle.medium_20.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  onPressed: widget.onDone,
                  child: const Text('엔터'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

const _initials = 'ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ';
const _vowels = 'ㅏㅐㅑㅒㅓㅔㅕㅖㅗㅘㅙㅚㅛㅜㅝㅞㅟㅠㅡㅢㅣ';
const _finals = ' ㄱㄲㄳㄴㄵㄶㄷㄹㄺㄻㄼㄽㄾㄿㅀㅁㅂㅄㅅㅆㅇㅈㅊㅋㅌㅍㅎ';
const _joinedVowels = {
  'ㅗㅏ': 'ㅘ',
  'ㅗㅐ': 'ㅙ',
  'ㅗㅣ': 'ㅚ',
  'ㅜㅓ': 'ㅝ',
  'ㅜㅔ': 'ㅞ',
  'ㅜㅣ': 'ㅟ',
  'ㅡㅣ': 'ㅢ',
};
const _joinedFinals = {
  'ㄱㅅ': 'ㄳ',
  'ㄴㅈ': 'ㄵ',
  'ㄴㅎ': 'ㄶ',
  'ㄹㄱ': 'ㄺ',
  'ㄹㅁ': 'ㄻ',
  'ㄹㅂ': 'ㄼ',
  'ㄹㅅ': 'ㄽ',
  'ㄹㅌ': 'ㄾ',
  'ㄹㅍ': 'ㄿ',
  'ㄹㅎ': 'ㅀ',
  'ㅂㅅ': 'ㅄ',
};

// Compose Dubeolsik keystrokes into Unicode syllables for the catalog filter.
String _composeHangul(List<String> keys) {
  final result = StringBuffer();
  String? initial;
  String? vowel;
  String? firstFinal;
  String? secondFinal;

  void flush() {
    if (initial != null && vowel != null) {
      final tail = secondFinal == null
          ? firstFinal ?? ' '
          : _joinedFinals['$firstFinal$secondFinal']!;
      result.writeCharCode(0xAC00 +
          (_initials.indexOf(initial!) * 21 + _vowels.indexOf(vowel!)) * 28 +
          _finals.indexOf(tail));
    } else {
      result.write(initial ?? '');
      result.write(vowel ?? '');
    }
    initial = vowel = firstFinal = secondFinal = null;
  }

  for (final key in keys) {
    if (_vowels.contains(key)) {
      if (firstFinal != null) {
        final nextInitial = secondFinal ?? firstFinal;
        if (secondFinal == null) firstFinal = null;
        secondFinal = null;
        flush();
        initial = nextInitial;
      } else if (vowel != null) {
        final joined = _joinedVowels['$vowel$key'];
        if (joined != null) {
          vowel = joined;
          continue;
        }
        flush();
      }
      vowel = key;
    } else if (_initials.contains(key)) {
      if (initial != null && vowel != null && _finals.contains(key)) {
        if (firstFinal == null) {
          firstFinal = key;
          continue;
        }
        if (secondFinal == null &&
            _joinedFinals.containsKey('$firstFinal$key')) {
          secondFinal = key;
          continue;
        }
      }
      flush();
      initial = key;
    } else {
      flush();
      result.write(key);
    }
  }
  flush();
  return result.toString();
}
