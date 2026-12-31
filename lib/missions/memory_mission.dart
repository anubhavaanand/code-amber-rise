import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../theme/app_theme.dart';
import 'mission_utils.dart';

class MemoryMission extends StatefulWidget {
  final int difficulty; // 1-5
  final VoidCallback onComplete;

  /// Called when two flipped cards do not match, for attempt counting
  /// (#20, #255).
  final VoidCallback? onAttemptFailed;
  
  const MemoryMission({
    Key? key,
    required this.difficulty,
    required this.onComplete,
    this.onAttemptFailed,
  }) : super(key: key);

  @override
  State<MemoryMission> createState() => _MemoryMissionState();
}

class _MemoryMissionState extends State<MemoryMission> {
  late List<MemoryCard> _cards;
  int? _firstCardIndex;
  int? _secondCardIndex;
  int _matchesFound = 0;
  int _totalPairs = 0;
  bool _isProcessing = false;
  int _attempts = 0;
  bool _completed = false;
  
  // Emojis for card matching
  static const List<String> _allEmojis = [
    '🌟', '🔥', '💎', '🎯', '🚀', '⚡', '🌈', '🎪',
    '🦄', '🌸', '🍀', '🎵', '🎨', '🌙', '🦋', '🍭',
    '🎲', '🎸', '🌺', '🍉', '🦊', '🐬', '🌻', '🎁',
  ];
  
  @override
  void initState() {
    super.initState();
    _setupGame();
  }
  
  void _setupGame() {
    // Pairs based on difficulty (2-6 pairs)
    _totalPairs = clampMissionDifficulty(widget.difficulty) + 1;
    final random = Random();
    
    // Select random emojis for this game
    final shuffledEmojis = List<String>.from(_allEmojis)..shuffle(random);
    final selectedEmojis = shuffledEmojis.take(_totalPairs).toList();
    
    // Create pairs
    _cards = [];
    for (int i = 0; i < _totalPairs; i++) {
      _cards.add(MemoryCard(emoji: selectedEmojis[i], pairId: i));
      _cards.add(MemoryCard(emoji: selectedEmojis[i], pairId: i));
    }
    
    // Shuffle cards
    _cards.shuffle(random);
  }
  
  void _onCardTap(int index) {
    if (_isProcessing || _completed) return;
    if (_cards[index].isMatched) return;
    if (_cards[index].isFlipped) return;
    
    setState(() {
      _cards[index].isFlipped = true;
      
      if (_firstCardIndex == null) {
        _firstCardIndex = index;
      } else {
        _secondCardIndex = index;
        _isProcessing = true;
        _attempts++;
        _checkMatch();
      }
    });
  }
  
  void _completeMission() {
    if (_completed || !mounted) return;
    _completed = true;
    widget.onComplete();
  }

  void _checkMatch() async {
    await Future.delayed(const Duration(milliseconds: 500));

    if (!mounted) return;

    final first = _cards[_firstCardIndex!];
    final second = _cards[_secondCardIndex!];

    if (first.pairId == second.pairId) {
      // Match found!
      setState(() {
        first.isMatched = true;
        second.isMatched = true;
        _matchesFound++;
      });

      // Check if game complete
      if (_matchesFound == _totalPairs) {
        setState(() {
          _firstCardIndex = null;
          _secondCardIndex = null;
          _isProcessing = false;
        });
        await Future.delayed(const Duration(milliseconds: 300));
        _completeMission();
        return;
      }
    } else {
      // No match, flip back
      widget.onAttemptFailed?.call();
      setState(() {
        first.isFlipped = false;
        second.isFlipped = false;
      });
    }

    setState(() {
      _firstCardIndex = null;
      _secondCardIndex = null;
      _isProcessing = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    // Calculate grid columns based on total cards
    int crossAxisCount = _cards.length <= 8 ? 2 : (_cards.length <= 12 ? 3 : 4);
    
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            children: [
              // Header
              const SizedBox(height: 16),
              const Text(
                '🧠 Memory Match',
                style: TextStyle(
                  color: AppColors.onSurface,
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                ),
              ),
              
              const SizedBox(height: 8),
              
              Text(
                'Find all $_totalPairs matching pairs',
                style: TextStyle(
                  color: AppColors.onSurfaceVariant,
                  fontSize: 16,
                ),
              ),
              
              const SizedBox(height: 16),
              
              // Progress indicator
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _buildStatCard('Matched', '$_matchesFound / $_totalPairs'),
                  const SizedBox(width: 16),
                  _buildStatCard('Attempts', '$_attempts'),
                ],
              ),
              
              const SizedBox(height: 24),
              
              // Progress bar
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: missionProgress(_matchesFound, _totalPairs),
                  minHeight: 8,
                  backgroundColor: AppColors.onSurfaceGhost,
                  valueColor: AlwaysStoppedAnimation<Color>(
                    Color.lerp(
                      AppColors.primary,
                      AppColors.success,
                      missionProgress(_matchesFound, _totalPairs),
                    )!,
                  ),
                ),
              ),
              
              const SizedBox(height: 24),
              
              // Card grid
              Expanded(
                child: GridView.builder(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: crossAxisCount,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 10,
                  ),
                  itemCount: _cards.length,
                  itemBuilder: (context, index) {
                    return _buildCard(index);
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
  
  Widget _buildStatCard(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: const TextStyle(
              color: AppColors.primary,
              fontSize: 24,
              fontWeight: FontWeight.bold,
            ),
          ),
          Text(
            label,
            style: TextStyle(
              color: AppColors.onSurfaceVariant,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
  
  Widget _buildCard(int index) {
    final card = _cards[index];
    
    return GestureDetector(
      onTap: () => _onCardTap(index),
      child: AnimatedContainer(
        duration: AppMotion.adapt(context, AppMotion.medium),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: card.isMatched
                ? [AppColors.success, AppColors.successDim]
                : card.isFlipped
                    ? [AppColors.primary, AppColors.surfaceHighest]
                    : [AppColors.surfaceHigh, AppColors.surface],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            if (card.isFlipped || card.isMatched)
              BoxShadow(
                color: card.isMatched
                    ? AppColors.success.withValues(alpha: 0.3)
                    : AppColors.primary.withValues(alpha: 0.3),
                blurRadius: 12,
                spreadRadius: 2,
              ),
          ],
        ),
        child: Center(
          child: AnimatedSwitcher(
            duration: AppMotion.adapt(context, AppMotion.medium),
            child: card.isFlipped || card.isMatched
                ? Text(
                    card.emoji,
                    key: ValueKey(card.emoji),
                    style: const TextStyle(fontSize: 40),
                  )
                    .animate()
                    .scale(duration: 200.ms, curve: Curves.easeOut)
                : const Icon(
                    Icons.help_outline,
                    key: ValueKey('hidden'),
                    color: AppColors.onSurfaceGhost,
                    size: 40,
                  ),
          ),
        ),
      ),
    )
        .animate(delay: (50 * index).ms)
        .fadeIn()
        .scale(begin: const Offset(0.8, 0.8), end: const Offset(1, 1));
  }
}

class MemoryCard {
  final String emoji;
  final int pairId;
  bool isFlipped;
  bool isMatched;
  
  MemoryCard({
    required this.emoji,
    required this.pairId,
    this.isFlipped = false,
    this.isMatched = false,
  });
}
