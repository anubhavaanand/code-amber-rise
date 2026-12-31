import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../theme/app_theme.dart';
import 'mission_utils.dart';

/// Rejects input that inserts more than one character at once, which blocks
/// clipboard paste and word-suggestion commits while still allowing typing.
class NoPasteTextInputFormatter extends TextInputFormatter {
  const NoPasteTextInputFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final inserted = newValue.text.length - oldValue.text.length;
    if (inserted > 1) return oldValue;
    return newValue;
  }
}
class TypingMission extends StatefulWidget {
  final int difficulty; // 1-5
  final VoidCallback onComplete;

  /// Called when the typed input does not match, for attempt counting
  /// (#20, #255).
  final VoidCallback? onAttemptFailed;
  
  const TypingMission({
    Key? key,
    required this.difficulty,
    required this.onComplete,
    this.onAttemptFailed,
  }) : super(key: key);

  @override
  State<TypingMission> createState() => _TypingMissionState();
}

class _TypingMissionState extends State<TypingMission> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  
  late String _targetSentence;
  late int _sentencesRequired;
  int _sentencesCompleted = 0;
  int _difficulty = 1;
  bool _showError = false;
  bool _showSuccess = false;
  bool _isCompleting = false;
  bool _completed = false;
  
  // Sentences by difficulty
  static const _easySentences = [
    'Good morning sunshine',
    'Wake up and smile',
    'Today is a new day',
    'Rise and shine now',
    'Time to get up',
  ];
  
  static const _mediumSentences = [
    'The early bird catches the worm',
    'Every day is a fresh start',
    'Make today absolutely amazing',
    'Opportunities await the awake',
    'Seize the day with energy',
  ];
  
  static const _hardSentences = [
    'Success comes to those who wake up early',
    'The greatest glory is rising every day',
    'Your future is created by what you do today',
    'Dream big, wake up, and make it happen',
    'A journey of a thousand miles begins now',
  ];
  
  static const _veryHardSentences = [
    'The difference between ordinary and extraordinary is that little extra effort',
    'Life is what happens when you are busy making other plans, so wake up',
    'Do not wait for opportunity, create it by starting your day with purpose',
  ];
  
  static const _extremeSentences = [
    'In the middle of difficulty lies opportunity, embrace it with open eyes today',
    'Yesterday is history, tomorrow is a mystery, but today is a gift, that is why it is called present',
    'The only way to do great work is to love what you do and start doing it right now',
  ];
  
  @override
  void initState() {
    super.initState();
    _difficulty = clampMissionDifficulty(widget.difficulty);
    _sentencesRequired = (_difficulty / 2).ceil();
    _generateSentence();
    
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _focusNode.requestFocus();
    });
  }
  
  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }
  
  void _generateSentence() {
    final random = Random();
    List<String> sentences;
    
    switch (_difficulty) {
      case 1:
        sentences = _easySentences;
        break;
      case 2:
        sentences = _mediumSentences;
        break;
      case 3:
        sentences = _hardSentences;
        break;
      case 4:
        sentences = _veryHardSentences;
        break;
      case 5:
      default:
        sentences = _extremeSentences;
        break;
    }
    
    _targetSentence = sentences[random.nextInt(sentences.length)];
  }
  
  void _completeMission() {
    if (_completed || !mounted) return;
    _completed = true;
    widget.onComplete();
  }

  void _checkInput() {
    if (_isCompleting || _completed) return;
    final input = _controller.text.trim();
    final target = _targetSentence.trim();

    // Case-insensitive comparison
    if (input.toLowerCase() == target.toLowerCase()) {
      setState(() {
        _showSuccess = true;
        _sentencesCompleted++;
      });

      if (_sentencesCompleted >= _sentencesRequired) {
        // Mission complete
        _isCompleting = true;
        Future.delayed(const Duration(milliseconds: 500), () {
          _completeMission();
        });
      } else {
        // Next sentence
        _isCompleting = true;
        Future.delayed(const Duration(milliseconds: 600), () {
          if (!mounted) return;
          setState(() {
            _showSuccess = false;
            _isCompleting = false;
            _controller.clear();
            _generateSentence();
          });
        });
      }
    } else {
      // Wrong input
      setState(() => _showError = true);
      widget.onAttemptFailed?.call();
      Future.delayed(const Duration(milliseconds: 500), () {
        if (mounted) {
          setState(() => _showError = false);
        }
      });
    }
  }

  double get _typingAccuracy {
    final input = _controller.text.toLowerCase();
    final target = _targetSentence.toLowerCase();
    
    if (input.isEmpty) return 0;
    
    int correct = 0;
    for (int i = 0; i < input.length && i < target.length; i++) {
      if (input[i] == target[i]) correct++;
    }
    
    return clampMissionProgress(correct / target.length);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Header
              const Text(
                '⌨️ Type to Wake Up',
                style: TextStyle(
                  color: AppColors.onSurface,
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                ),
              )
                  .animate()
                  .fadeIn()
                  .slideY(begin: -0.3, end: 0),
              
              const SizedBox(height: 8),
              
              Text(
                'Sentence ${_sentencesCompleted + 1} of $_sentencesRequired',
                style: TextStyle(
                  color: AppColors.onSurfaceVariant,
                  fontSize: 16,
                ),
              ),
              
              const SizedBox(height: 32),
              
              // Target sentence card
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: _showSuccess
                        ? [AppColors.success, AppColors.successDim]
                        : _showError
                            ? [AppColors.error, AppColors.errorDim]
                            : [AppColors.surface, AppColors.surfaceHigh],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: _showSuccess
                          ? AppColors.success.withValues(alpha: 0.3)
                          : _showError
                              ? AppColors.error.withValues(alpha: 0.3)
                              : Colors.transparent,
                      blurRadius: 20,
                      spreadRadius: 5,
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    const Text(
                      'Type this sentence:',
                      style: TextStyle(
                        color: AppColors.onSurfaceVariant,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      _targetSentence,
                      style: const TextStyle(
                        color: AppColors.onSurface,
                        fontSize: 20,
                        fontWeight: FontWeight.w500,
                        height: 1.4,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              )
                  .animate(target: _showError ? 1 : 0)
                  .shake(duration: 500.ms, hz: 4),
              
              const SizedBox(height: 32),
              
              // Accuracy indicator
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'Accuracy: ',
                    style: TextStyle(
                      color: AppColors.onSurfaceVariant,
                      fontSize: 14,
                    ),
                  ),
                  Text(
                    '${(_typingAccuracy * 100).toInt()}%',
                    style: TextStyle(
                      color: Color.lerp(
                        AppColors.error,
                        AppColors.success,
                        _typingAccuracy,
                      ),
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              
              const SizedBox(height: 16),
              
              // Input field
              TextField(
                controller: _controller,
                focusNode: _focusNode,
                enabled: !_isCompleting,
                textCapitalization: TextCapitalization.sentences,
                autocorrect: false,
                enableSuggestions: false,
                enableInteractiveSelection: false,
                contextMenuBuilder: (_, __) => const SizedBox.shrink(),
                inputFormatters: const [NoPasteTextInputFormatter()],
                style: const TextStyle(
                  color: AppColors.onSurface,
                  fontSize: 18,
                ),
                decoration: InputDecoration(
                  hintText: 'Start typing here...',
                  hintStyle: TextStyle(
                    color: AppColors.onSurfaceFaint,
                  ),
                  filled: true,
                  fillColor: AppColors.surface,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide.none,
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 18,
                  ),
                ),
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _checkInput(),
              ),
              
              const SizedBox(height: 24),
              
              // Submit button
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _isCompleting ? null : _checkInput,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: AppColors.background,
                    padding: const EdgeInsets.symmetric(vertical: 18),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: const Text(
                    'Submit',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
              
              if (_showSuccess) ...[
                const SizedBox(height: 24),
                const Icon(
                  Icons.check_circle,
                  color: AppColors.success,
                  size: 64,
                )
                    .animate()
                    .scale(duration: 500.ms, curve: Curves.elasticOut),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
