import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

void main() {
  runApp(const IslandCatcherApp());
}

class IslandCatcherApp extends StatelessWidget {
  const IslandCatcherApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Island Catcher',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF0F172A),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF14B8A6),
          secondary: Color(0xFFF59E0B),
          surface: Color(0xFF1E293B),
        ),
        useMaterial3: true,
      ),
      home: const GamePage(),
    );
  }
}

enum ItemKind { orb, star, blob }

class FallingItem {
  FallingItem({
    required this.x,
    required this.y,
    required this.vy,
    required this.radius,
    required this.kind,
    required this.phase,
  });

  double x;
  double y;
  double vy;
  double radius;
  ItemKind kind;
  double phase;
}

class CatchParticle {
  CatchParticle({
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.life,
    required this.color,
  });

  double x;
  double y;
  double vx;
  double vy;
  double life;
  Color color;
}

class GamePage extends StatefulWidget {
  const GamePage({super.key});

  @override
  State<GamePage> createState() => _GamePageState();
}

class _GamePageState extends State<GamePage>
    with SingleTickerProviderStateMixin {
  final Random _rng = Random();
  final FocusNode _focusNode = FocusNode();

  late final Ticker _ticker;
  Duration? _lastElapsed;

  // Game state
  int _score = 0;
  int _bestScore = 0;
  int _lives = 3;
  String _status = 'ready'; // 'ready' | 'playing' | 'gameover'
  String _speedMode = 'normal'; // 'normal' | 'fast'

  // Normalized coordinates (0..1 horizontally, 0..1 vertically)
  double _paddleX = 0.5;
  double _paddleWidthNorm = 0.2;
  double _paddleYNorm = 0.86;
  double _sizeScale = 1.0;
  double _spawnTimer = 0.0;
  double _elapsedSec = 0.0;
  double _flashTimer = 0.0;
  Color _flashColor = Colors.transparent;

  final List<FallingItem> _items = [];
  final List<CatchParticle> _particles = [];

  // Keyboard state
  bool _moveLeft = false;
  bool _moveRight = false;

  // Track last emitted values to avoid redundant JS calls
  int _lastEmittedScore = -1;
  int _lastEmittedBest = -1;
  int _lastEmittedLives = -1;
  String _lastEmittedStatus = '';
  String _lastEmittedSpeed = '';

  @override
  void initState() {
    super.initState();
    _registerJsControls();
    _ticker = createTicker(_onTick)..start();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _emitStateToHost(force: true);
      if (mounted) {
        _focusNode.requestFocus();
      }
    });
  }

  @override
  void dispose() {
    _ticker.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _registerJsControls() {
    final control = JSObject();
    control.setProperty('startGame'.toJS, _startGame.toJS);
    control.setProperty('resetGame'.toJS, _resetGame.toJS);
    control.setProperty('setSpeedMode'.toJS, _setSpeedModeFromJs.toJS);
    globalContext.setProperty('__flutterGameControl'.toJS, control);
  }

  void _setSpeedModeFromJs(JSString mode) {
    final value = mode.toDart;
    if (value == 'normal' || value == 'fast') {
      if (_speedMode != value) {
        setState(() {
          _speedMode = value;
        });
        _emitStateToHost(force: true);
      }
    }
  }

  void _emitStateToHost({bool force = false}) {
    if (!force &&
        _score == _lastEmittedScore &&
        _bestScore == _lastEmittedBest &&
        _lives == _lastEmittedLives &&
        _status == _lastEmittedStatus &&
        _speedMode == _lastEmittedSpeed) {
      return;
    }

    _lastEmittedScore = _score;
    _lastEmittedBest = _bestScore;
    _lastEmittedLives = _lives;
    _lastEmittedStatus = _status;
    _lastEmittedSpeed = _speedMode;

    final callback = globalContext.getProperty('__onFlutterGameState'.toJS);
    if (callback != null && callback.isA<JSFunction>()) {
      globalContext.callMethodVarArgs<JSAny?>(
        '__onFlutterGameState'.toJS,
        [
          _score.toJS,
          _bestScore.toJS,
          _lives.toJS,
          _status.toJS,
          _speedMode.toJS,
        ],
      );
    }
  }

  void _startGame() {
    setState(() {
      _score = 0;
      _lives = 3;
      _status = 'playing';
      _items.clear();
      _particles.clear();
      _spawnTimer = 0.2;
      _elapsedSec = 0.0;
      _paddleX = 0.5;
      _flashTimer = 0.0;
    });
    _emitStateToHost(force: true);
    _focusNode.requestFocus();
  }

  void _resetGame() {
    setState(() {
      _score = 0;
      _lives = 3;
      _status = 'ready';
      _items.clear();
      _particles.clear();
      _paddleX = 0.5;
      _flashTimer = 0.0;
    });
    _emitStateToHost(force: true);
  }

  double get _speedMultiplier => _speedMode == 'fast' ? 1.45 : 1.0;

  void _onTick(Duration elapsed) {
    final prev = _lastElapsed;
    _lastElapsed = elapsed;
    if (prev == null) return;

    final rawDt = (elapsed - prev).inMicroseconds / 1e6;
    final dt = rawDt.clamp(0.0, 0.05);

    _elapsedSec += dt;

    if (_flashTimer > 0) {
      _flashTimer = max(0.0, _flashTimer - dt);
    }

    // Update particles even outside active play for smooth feedback
    for (int i = _particles.length - 1; i >= 0; i--) {
      final p = _particles[i];
      p.x += p.vx * dt;
      p.y += p.vy * dt;
      p.vy += 0.35 * dt;
      p.life -= dt * 2.2;
      if (p.life <= 0) {
        _particles.removeAt(i);
      }
    }

    if (_status != 'playing') {
      if (_particles.isNotEmpty || _flashTimer > 0) {
        setState(() {});
      }
      return;
    }

    // Keyboard movement
    final moveDir = (_moveRight ? 1.0 : 0.0) - (_moveLeft ? 1.0 : 0.0);
    if (moveDir != 0) {
      final paddleSpeed = _speedMode == 'fast' ? 1.15 : 0.9;
      _paddleX = (_paddleX + moveDir * paddleSpeed * dt)
          .clamp(_paddleWidthNorm / 2, 1.0 - _paddleWidthNorm / 2);
    }

    // Spawn falling items
    _spawnTimer -= dt;
    if (_spawnTimer <= 0) {
      final difficulty = (_elapsedSec / 35.0).clamp(0.0, 0.45);
      final baseInterval = _speedMode == 'fast' ? 0.52 : 0.72;
      _spawnTimer =
          max(0.28, baseInterval - difficulty * 0.28) + _rng.nextDouble() * 0.16;

      final roll = _rng.nextDouble();
      final ItemKind kind;
      final double radius;
      final double baseVy;
      if (roll < 0.56) {
        kind = ItemKind.orb;
        radius = 12.0;
        baseVy = 0.28 + _rng.nextDouble() * 0.12;
      } else if (roll < 0.72) {
        kind = ItemKind.star;
        radius = 13.0;
        baseVy = 0.35 + _rng.nextDouble() * 0.12;
      } else {
        kind = ItemKind.blob;
        radius = 14.0;
        baseVy = 0.30 + _rng.nextDouble() * 0.16;
      }

      _items.add(
        FallingItem(
          x: 0.06 + _rng.nextDouble() * 0.88,
          y: -0.05,
          vy: (baseVy + difficulty * 0.18) * _speedMultiplier,
          radius: radius,
          kind: kind,
          phase: _rng.nextDouble() * pi * 2,
        ),
      );
    }

    // Update falling items & check collisions
    final paddleY = _paddleYNorm;
    const paddleHitHalfY = 0.045;
    final paddleHalfW = _paddleWidthNorm / 2;

    bool stateChanged = false;

    for (int i = _items.length - 1; i >= 0; i--) {
      final item = _items[i];
      item.y += item.vy * dt;

      final hitX = (item.x - _paddleX).abs() <= paddleHalfW + 0.032;
      final hitY = (item.y - paddleY).abs() <= paddleHitHalfY;

      if (hitX && hitY) {
        _items.removeAt(i);
        if (item.kind == ItemKind.orb) {
          _score += 10;
          _spawnBurst(item.x, paddleY, const Color(0xFF14B8A6), 8);
        } else if (item.kind == ItemKind.star) {
          _score += 30;
          _spawnBurst(item.x, paddleY, const Color(0xFFFBBF24), 14);
        } else {
          _lives -= 1;
          _flashTimer = 0.28;
          _flashColor = const Color(0xFFEF4444);
          _spawnBurst(item.x, paddleY, const Color(0xFFFB7185), 14);
        }

        if (_score > _bestScore) {
          _bestScore = _score;
        }
        if (_lives <= 0) {
          _lives = 0;
          _status = 'gameover';
        }
        stateChanged = true;
        continue;
      }

      if (item.y > 1.08) {
        _items.removeAt(i);
      }
    }

    setState(() {});
    if (stateChanged) {
      _emitStateToHost();
    }
  }

  void _spawnBurst(double x, double y, Color color, int count) {
    for (int i = 0; i < count; i++) {
      final angle = _rng.nextDouble() * pi * 2;
      final speed = 0.12 + _rng.nextDouble() * 0.28;
      _particles.add(
        CatchParticle(
          x: x,
          y: y,
          vx: cos(angle) * speed,
          vy: sin(angle) * speed - 0.12,
          life: 0.7 + _rng.nextDouble() * 0.4,
          color: color,
        ),
      );
    }
  }

  void _updatePaddleFromPointer(Offset localPos, double width) {
    if (width <= 0) return;
    final norm = (localPos.dx / width)
        .clamp(_paddleWidthNorm / 2, 1.0 - _paddleWidthNorm / 2);
    if ((norm - _paddleX).abs() > 0.001) {
      setState(() {
        _paddleX = norm;
      });
    }
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    final key = event.logicalKey;
    final isDown = event is KeyDownEvent || event is KeyRepeatEvent;
    final isUp = event is KeyUpEvent;

    if (key == LogicalKeyboardKey.arrowLeft || key == LogicalKeyboardKey.keyA) {
      if (isDown) _moveLeft = true;
      if (isUp) _moveLeft = false;
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.keyD) {
      if (isDown) _moveRight = true;
      if (isUp) _moveRight = false;
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.space && event is KeyDownEvent) {
      if (_status != 'playing') {
        _startGame();
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      body: Focus(
        focusNode: _focusNode,
        autofocus: true,
        onKeyEvent: _handleKeyEvent,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final height = constraints.maxHeight;
            final compactWidth = width < 420;
            final compactHeight = height < 340;
            final compactOverlay = compactWidth || compactHeight;
            _paddleWidthNorm = compactWidth ? 0.30 : (width < 600 ? 0.24 : 0.19);
            final bottomClearance = max(32.0, height * 0.12);
            _paddleYNorm = height > 0
                ? (1.0 - bottomClearance / height).clamp(0.76, 0.88)
                : 0.86;
            _sizeScale = (min(width, height) / 380.0).clamp(0.78, 1.05);

            return Listener(
              onPointerDown: (e) {
                _focusNode.requestFocus();
                _updatePaddleFromPointer(e.localPosition, width);
              },
              onPointerMove: (e) {
                _updatePaddleFromPointer(e.localPosition, width);
              },
              child: MouseRegion(
                onHover: (e) {
                  if (_status == 'playing') {
                    _updatePaddleFromPointer(e.localPosition, width);
                  }
                },
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    CustomPaint(
                      painter: _ArenaPainter(
                        paddleX: _paddleX,
                        paddleWidthNorm: _paddleWidthNorm,
                        paddleYNorm: _paddleYNorm,
                        sizeScale: _sizeScale,
                        items: _items,
                        particles: _particles,
                        elapsedSec: _elapsedSec,
                        flashTimer: _flashTimer,
                        flashColor: _flashColor,
                      ),
                    ),
                    // Subtle in-canvas legend at top
                    Positioned(
                      top: compactHeight ? 8 : 12,
                      left: compactWidth ? 10 : 16,
                      right: compactWidth ? 10 : 16,
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          _CanvasChip(
                            label: '● +10  ★ +30  ▲ -1',
                            color: const Color(0xFF94A3B8),
                            compact: compactWidth,
                          ),
                          _CanvasChip(
                            label: _speedMode == 'fast' ? 'SPEED 1.45×' : 'SPEED 1.0×',
                            color: _speedMode == 'fast'
                                ? const Color(0xFFFBBF24)
                                : const Color(0xFF5EEAD4),
                            compact: compactWidth,
                          ),
                        ],
                      ),
                    ),
                    if (_status == 'ready')
                      _OverlayCard(
                        title: 'ISLAND CATCHER',
                        subtitle: '틸 오브(+10)와 골드 스타(+30)를 받고,\n코랄 블롭(▲)은 피하세요.',
                        buttonLabel: '게임 시작',
                        compact: compactOverlay,
                        onPressed: _startGame,
                      ),
                    if (_status == 'gameover')
                      _OverlayCard(
                        title: 'GAME OVER',
                        subtitle: '최종 점수 $_score점 · 최고 기록 $_bestScore점',
                        buttonLabel: '다시 플레이',
                        compact: compactOverlay,
                        onPressed: _startGame,
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _CanvasChip extends StatelessWidget {
  const _CanvasChip({
    required this.label,
    required this.color,
    this.compact = false,
  });

  final String label;
  final Color color;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 10, vertical: compact ? 3 : 4),
      decoration: BoxDecoration(
        color: const Color(0xCC1E293B),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: const Color(0x33FFFFFF)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: compact ? 10 : 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.3,
          color: color,
        ),
      ),
    );
  }
}

class _OverlayCard extends StatelessWidget {
  const _OverlayCard({
    required this.title,
    required this.subtitle,
    required this.buttonLabel,
    required this.onPressed,
    this.compact = false,
  });

  final String title;
  final String subtitle;
  final String buttonLabel;
  final VoidCallback onPressed;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(12, compact ? 38 : 44, 12, 16),
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: compact ? 290 : 340),
            child: Container(
              padding: EdgeInsets.symmetric(
                horizontal: compact ? 20 : 28,
                vertical: compact ? 18 : 24,
              ),
              decoration: BoxDecoration(
                color: const Color(0xEB0F172A),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0x4414B8A6)),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x66000000),
                    blurRadius: 24,
                    offset: Offset(0, 10),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: compact ? 18 : 22,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.1,
                      color: Colors.white,
                    ),
                  ),
                  SizedBox(height: compact ? 8 : 10),
                  Text(
                    subtitle,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: compact ? 12 : 13,
                      height: 1.45,
                      color: const Color(0xFFCBD5E1),
                    ),
                  ),
                  SizedBox(height: compact ? 14 : 18),
                  FilledButton(
                    onPressed: onPressed,
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF14B8A6),
                      foregroundColor: const Color(0xFF042F2E),
                      padding: EdgeInsets.symmetric(
                        horizontal: compact ? 20 : 24,
                        vertical: compact ? 10 : 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: Text(
                      buttonLabel,
                      style: TextStyle(
                        fontSize: compact ? 13 : 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ArenaPainter extends CustomPainter {
  _ArenaPainter({
    required this.paddleX,
    required this.paddleWidthNorm,
    required this.paddleYNorm,
    required this.sizeScale,
    required this.items,
    required this.particles,
    required this.elapsedSec,
    required this.flashTimer,
    required this.flashColor,
  });

  final double paddleX;
  final double paddleWidthNorm;
  final double paddleYNorm;
  final double sizeScale;
  final List<FallingItem> items;
  final List<CatchParticle> particles;
  final double elapsedSec;
  final double flashTimer;
  final Color flashColor;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;

    // Background subtle gradient
    final bgPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF0F172A), Color(0xFF162133)],
      ).createShader(rect);
    canvas.drawRect(rect, bgPaint);

    // Horizon deck line positioned relative to dynamic paddle height
    final deckY = min(size.height - 10.0, size.height * paddleYNorm + 14.0 * sizeScale);
    final deckPaint = Paint()
      ..color = const Color(0x2294A3B8)
      ..strokeWidth = 1;
    canvas.drawLine(Offset(0, deckY), Offset(size.width, deckY), deckPaint);

    // Draw falling items
    for (final item in items) {
      final center = Offset(item.x * size.width, item.y * size.height);
      final r = item.radius * sizeScale;
      if (item.kind == ItemKind.orb) {
        final glow = Paint()..color = const Color(0x3814B8A6);
        canvas.drawCircle(center, r + 5 * sizeScale, glow);

        final fill = Paint()..color = const Color(0xFF14B8A6);
        canvas.drawCircle(center, r, fill);

        final shine = Paint()..color = const Color(0xAA99F6E4);
        canvas.drawCircle(
          center + Offset(-r * 0.3, -r * 0.3),
          r * 0.28,
          shine,
        );
      } else if (item.kind == ItemKind.star) {
        final glow = Paint()..color = const Color(0x3DF59E0B);
        canvas.drawCircle(center, r + 6 * sizeScale, glow);

        final path = _starPath(
          center,
          r * 1.15,
          r * 0.52,
          5,
          elapsedSec * 1.8 + item.phase,
        );
        canvas.drawPath(path, Paint()..color = const Color(0xFFFBBF24));
      } else {
        // Heavy JS blob (danger triangle/hazard)
        final glow = Paint()..color = const Color(0x38EF4444);
        canvas.drawCircle(center, r + 5 * sizeScale, glow);

        final path = Path();
        for (int i = 0; i < 3; i++) {
          final angle = -pi / 2 + i * (2 * pi / 3) + sin(elapsedSec * 3 + item.phase) * 0.14;
          final pt = Offset(
            center.dx + cos(angle) * r * 1.15,
            center.dy + sin(angle) * r * 1.15,
          );
          if (i == 0) {
            path.moveTo(pt.dx, pt.dy);
          } else {
            path.lineTo(pt.dx, pt.dy);
          }
        }
        path.close();
        canvas.drawPath(path, Paint()..color = const Color(0xFFFB7185));
      }
    }

    // Draw particles
    for (final p in particles) {
      final alpha = p.life.clamp(0.0, 1.0);
      final paint = Paint()..color = p.color.withValues(alpha: alpha);
      canvas.drawCircle(
        Offset(p.x * size.width, p.y * size.height),
        (2.5 + alpha * 3.0) * sizeScale,
        paint,
      );
    }

    // Draw catcher paddle
    final pw = paddleWidthNorm * size.width;
    final ph = 13.0 * sizeScale;
    final px = paddleX * size.width - pw / 2;
    final py = size.height * paddleYNorm - ph / 2;
    final paddleRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(px, py, pw, ph),
      const Radius.circular(8),
    );

    canvas.drawRRect(
      paddleRect.inflate(3 * sizeScale),
      Paint()..color = const Color(0x3314B8A6),
    );
    canvas.drawRRect(
      paddleRect,
      Paint()..color = const Color(0xFF14B8A6),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(px + 10 * sizeScale, py + 3 * sizeScale, max(8.0, pw - 20 * sizeScale), 4 * sizeScale),
        const Radius.circular(3),
      ),
      Paint()..color = const Color(0x99CCFBF1),
    );

    // Damage flash overlay
    if (flashTimer > 0) {
      canvas.drawRect(
        rect,
        Paint()..color = flashColor.withValues(alpha: flashTimer * 0.55),
      );
    }
  }

  Path _starPath(
    Offset center,
    double outerR,
    double innerR,
    int points,
    double rotation,
  ) {
    final path = Path();
    for (int i = 0; i < points * 2; i++) {
      final r = i.isEven ? outerR : innerR;
      final angle = rotation + i * (pi / points);
      final pt = Offset(
        center.dx + cos(angle) * r,
        center.dy + sin(angle) * r,
      );
      if (i == 0) {
        path.moveTo(pt.dx, pt.dy);
      } else {
        path.lineTo(pt.dx, pt.dy);
      }
    }
    path.close();
    return path;
  }

  @override
  bool shouldRepaint(covariant _ArenaPainter oldDelegate) => true;
}
