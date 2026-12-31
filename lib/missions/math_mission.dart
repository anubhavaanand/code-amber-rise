import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../theme/app_theme.dart';
import 'mission_utils.dart';

class MathMission extends StatefulWidget {
  final int difficulty; // 1-5
  final VoidCallback onComplete;

  /// Called when the user submits a wrong answer, so the ring screen can
  /// count failed attempts (#20, #255).
  final VoidCallback? onAttemptFailed;
  
  const MathMission({
    Key? key,
    required this.difficulty,
    required this.onComplete,
    this.onAttemptFailed,
  }) : super(key: key);

  @override
  State<MathMission> createState() => _MathMissionState();
}

class _MathMissionState extends State<MathMission> {
  final TextEditingController _answerController = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  
  late int _num1, _num2, _num3, _correctAnswer;
  late String _operation;
  int _problemsSolved = 0;
  int _problemsRequired = 1;
  int _difficulty = 1;
  bool _isCorrect = false;
  bool _showError = false;
  bool _isCompleting = false;
  bool _completed = false;
  
  @override
  void initState() {
    super.initState();
    _difficulty = clampMissionDifficulty(widget.difficulty);
    _problemsRequired = _calculateProblemsRequired();
    _generateProblem();
    
    // Auto-focus input field
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _focusNode.requestFocus();
    });
  }
  
  @override
  void dispose() {
    _answerController.dispose();
    _focusNode.dispose();
    super.dispose();
  }
  
  int _calculateProblemsRequired() {
    // Difficulty 1: 1 problem, Difficulty 5: 3 problems
    return (_difficulty / 2).ceil();
  }
  
  void _generateProblem() {
    final random = Random();
    
    switch (_difficulty) {
      case 1: // Easy: Single-digit addition
        _num1 = random.nextInt(9) + 1;
        _num2 = random.nextInt(9) + 1;
        _correctAnswer = _num1 + _num2;
        _operation = '$_num1 + $_num2';
        break;
        
      case 2: // Medium: Two-digit addition/subtraction
        _num1 = random.nextInt(50) + 10;
        _num2 = random.nextInt(30) + 5;
        final isAddition = random.nextBool();
        if (isAddition) {
          _correctAnswer = _num1 + _num2;
          _operation = '$_num1 + $_num2';
        } else {
          _correctAnswer = _num1 - _num2;
          _operation = '$_num1 - $_num2';
        }
        break;
        
      case 3: // Hard: Simple multiplication
        _num1 = random.nextInt(12) + 2;
        _num2 = random.nextInt(12) + 2;
        _correctAnswer = _num1 * _num2;
        _operation = '$_num1 × $_num2';
        break;
        
      case 4: // Very Hard: Multi-step
        _num1 = random.nextInt(20) + 10;
        _num2 = random.nextInt(15) + 5;
        _num3 = random.nextInt(10) + 5;
        _correctAnswer = (_num1 + _num2) * _num3;
        _operation = '($_num1 + $_num2) × $_num3';
        break;
        
      case 5: // Extreme: Complex multi-step
        _num1 = random.nextInt(50) + 10;
        _num2 = random.nextInt(50) + 10;
        _num3 = random.nextInt(20) + 5;
        final temp = _num1 * _num2;
        _correctAnswer = temp + _num3;
        _operation = '($_num1 × $_num2) + $_num3';
        break;
        
      default:
        // Defensive fallback (difficulty is clamped above): never recurse.
        _num1 = random.nextInt(9) + 1;
        _num2 = random.nextInt(9) + 1;
        _correctAnswer = _num1 + _num2;
        _operation = '$_num1 + $_num2';
        break;
    }
  }

  void _completeMission() {
    if (_completed || !mounted) return;
    _completed = true;
    widget.onComplete();
  }
  
  void _checkAnswer() {
    if (_isCompleting || _completed) return;
    final userAnswer = int.tryParse(_answerController.text);

    if (userAnswer == null) {
      setState(() => _showError = true);
      widget.onAttemptFailed?.call();
      Future.delayed(const Duration(milliseconds: 300), () {
        if (mounted) setState(() => _showError = false);
      });
      return;
    }

    if (userAnswer == _correctAnswer) {
      setState(() {
        _isCorrect = true;
        _problemsSolved++;
      });

      if (_problemsSolved >= _problemsRequired) {
        // Mission complete! Guard so repeated taps only schedule once, and
        // never touch the tree or callback after dispose.
        _isCompleting = true;
        Future.delayed(const Duration(milliseconds: 500), () {
          _completeMission();
        });
      } else {
        // Next problem
        _isCompleting = true;
        Future.delayed(const Duration(milliseconds: 500), () {
          if (!mounted) return;
          setState(() {
            _isCorrect = false;
            _isCompleting = false;
            _answerController.clear();
            _generateProblem();
          });
        });
      }
    } else {
      // Wrong answer - shake and show error
      setState(() => _showError = true);
      _answerController.clear();
      widget.onAttemptFailed?.call();

      Future.delayed(const Duration(milliseconds: 300), () {
        if (mounted) setState(() => _showError = false);
      });
    }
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
              // Progress indicator
              Text(
                'Problem $_problemsSolved / $_problemsRequired',
                style: TextStyle(
                  color: AppColors.onSurfaceVariant,
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 40),
              
              // Math problem
              Container(
                padding: const EdgeInsets.all(32),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: _isCorrect
                        ? [AppColors.success, AppColors.successDim]
                        : _showError
                            ? [AppColors.error, AppColors.errorDim]
                            : [AppColors.surface, AppColors.surfaceHigh],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(
                      color: _isCorrect
                          ? AppColors.success.withValues(alpha: 0.3)
                          : _showError
                              ? AppColors.error.withValues(alpha: 0.3)
                              : Colors.transparent,
                      blurRadius: 20,
                      spreadRadius: 5,
                    ),
                  ],
                ),
                child: Text(
                  _operation,
                  style: const TextStyle(
                    color: AppColors.onSurface,
                    fontSize: 48,
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.center,
                ),
              )
                  .animate(target: _showError ? 1 : 0)
                  .shake(duration: 500.ms, hz: 4),
              
              const SizedBox(height: 60),
              
              // Answer input
              TextField(
                controller: _answerController,
                focusNode: _focusNode,
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.onSurface,
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                ),
                decoration: InputDecoration(
                  hintText: 'Your answer',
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
                    horizontal: 24,
                    vertical: 20,
                  ),
                ),
                onSubmitted: (_) => _checkAnswer(),
              ),
              
              const SizedBox(height: 24),
              
              // Submit button
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _isCompleting ? null : _checkAnswer,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: AppColors.background,
                    padding: const EdgeInsets.symmetric(vertical: 20),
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
              
              if (_isCorrect) ...[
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
