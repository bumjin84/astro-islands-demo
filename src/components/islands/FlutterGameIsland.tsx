import { useEffect, useRef, useState } from 'react';

interface FlutterGameIslandProps {
  baseUrl: string;
}

type GameStatus = 'ready' | 'playing' | 'gameover';
type SpeedMode = 'normal' | 'fast';
type MountPhase = 'idle' | 'loading' | 'mounted' | 'error';

interface FlutterGameControl {
  startGame?: () => void;
  resetGame?: () => void;
  setSpeedMode?: (mode: SpeedMode) => void;
}

declare global {
  interface Window {
    mountFlutterGame?: (hostElement: HTMLElement, gameBaseUrl: string) => Promise<void> | void;
    __onFlutterGameState?: (
      score: number,
      bestScore: number,
      lives: number,
      status: GameStatus,
      speedMode: SpeedMode
    ) => void;
    __flutterGameControl?: FlutterGameControl;
  }
}

const STATUS_LABEL: Record<GameStatus, string> = {
  ready: '대기 중',
  playing: '플레이 중',
  gameover: '게임 오버',
};

function loadBootstrapScript(src: string): Promise<void> {
  if (typeof window.mountFlutterGame === 'function') {
    return Promise.resolve();
  }

  return new Promise((resolve, reject) => {
    const existing = document.querySelector<HTMLScriptElement>(
      'script[data-flutter-bootstrap="island-catcher"]'
    );
    if (existing) {
      existing.addEventListener('load', () => resolve(), { once: true });
      existing.addEventListener('error', () => reject(new Error('스크립트 로드 실패')), {
        once: true,
      });
      return;
    }

    const script = document.createElement('script');
    script.src = src;
    script.async = true;
    script.dataset.flutterBootstrap = 'island-catcher';
    script.addEventListener('load', () => resolve(), { once: true });
    script.addEventListener('error', () => reject(new Error('flutter_bootstrap.js를 불러오지 못했습니다.')), {
      once: true,
    });
    document.head.appendChild(script);
  });
}

export default function FlutterGameIsland({ baseUrl }: FlutterGameIslandProps) {
  const shellRef = useRef<HTMLDivElement | null>(null);
  const hostRef = useRef<HTMLDivElement | null>(null);
  const [mountPhase, setMountPhase] = useState<MountPhase>('idle');
  const [errorMessage, setErrorMessage] = useState<string | null>(null);
  const [isExpanded, setIsExpanded] = useState(false);
  const [stageSize, setStageSize] = useState<{ w: number; h: number } | null>(null);

  const [score, setScore] = useState(0);
  const [bestScore, setBestScore] = useState(0);
  const [lives, setLives] = useState(3);
  const [gameStatus, setGameStatus] = useState<GameStatus>('ready');
  const [speedMode, setSpeedMode] = useState<SpeedMode>('normal');
  const [interopSynced, setInteropSynced] = useState(false);

  const normalizedBase = baseUrl.endsWith('/') ? baseUrl : `${baseUrl}/`;
  const gameBaseUrl = `${normalizedBase}flutter-game/`;

  useEffect(() => {
    window.__onFlutterGameState = (nextScore, nextBest, nextLives, nextStatus, nextSpeed) => {
      setScore(nextScore);
      setBestScore(nextBest);
      setLives(nextLives);
      setGameStatus(nextStatus);
      setSpeedMode(nextSpeed);
      setInteropSynced(true);
    };

    return () => {
      delete window.__onFlutterGameState;
    };
  }, []);

  useEffect(() => {
    const el = hostRef.current;
    if (!el) return;

    const updateSize = () => {
      const rect = el.getBoundingClientRect();
      if (rect.width > 0 && rect.height > 0) {
        setStageSize({ w: Math.round(rect.width), h: Math.round(rect.height) });
      }
    };

    updateSize();
    if (typeof ResizeObserver === 'undefined') {
      window.addEventListener('resize', updateSize);
      return () => window.removeEventListener('resize', updateSize);
    }

    const observer = new ResizeObserver(() => updateSize());
    observer.observe(el);
    return () => observer.disconnect();
  }, []);

  useEffect(() => {
    if (!isExpanded) return;

    const prevOverflow = document.body.style.overflow;
    document.body.style.overflow = 'hidden';

    const onKeyDown = (event: KeyboardEvent) => {
      if (event.key === 'Escape') {
        setIsExpanded(false);
      }
    };
    window.addEventListener('keydown', onKeyDown);

    return () => {
      document.body.style.overflow = prevOverflow;
      window.removeEventListener('keydown', onKeyDown);
    };
  }, [isExpanded]);

  const handleMount = async () => {
    if (mountPhase === 'loading' || mountPhase === 'mounted') return;
    const hostEl = hostRef.current;
    if (!hostEl) return;

    setMountPhase('loading');
    setErrorMessage(null);

    try {
      await loadBootstrapScript(`${gameBaseUrl}flutter_bootstrap.js`);
      if (typeof window.mountFlutterGame !== 'function') {
        throw new Error('window.mountFlutterGame 함수를 찾을 수 없습니다.');
      }
      await window.mountFlutterGame(hostEl, gameBaseUrl);
      setMountPhase('mounted');
      requestAnimationFrame(() => {
        shellRef.current?.scrollIntoView({ behavior: 'smooth', block: 'nearest' });
      });
    } catch (err) {
      setMountPhase('error');
      setErrorMessage(err instanceof Error ? err.message : 'Flutter 엔진 로드에 실패했습니다.');
    }
  };

  const handleSpeedChange = (mode: SpeedMode) => {
    setSpeedMode(mode);
    window.__flutterGameControl?.setSpeedMode?.(mode);
  };

  const handleReset = () => {
    window.__flutterGameControl?.resetGame?.();
  };

  const handleStartFromHost = () => {
    window.__flutterGameControl?.startGame?.();
  };

  const isMounted = mountPhase === 'mounted';

  return (
    <div className="island-card">
      <div className="island-top">
        <div className="island-tags">
          <span className="tag tag-flutter">Element Embedding</span>
          <span className="tag tag-visible">client:visible</span>
          <span className="status-pill" id="flutter-interop-status">
            {interopSynced ? (
              <>
                JS Interop <strong>양방향 연결됨</strong>
              </>
            ) : (
              '마운트 대기 중 (0 KB Flutter 엔진)'
            )}
          </span>
        </div>
        <span className="status-pill" id="flutter-host-size">
          {stageSize ? `hostElement · ${stageSize.w}×${stageSize.h}` : 'No iframe · hostElement'}
        </span>
      </div>

      <div
        ref={shellRef}
        className={`flutter-shell${isExpanded ? ' is-expanded' : ''}`}
      >
        {/* Host-side React HUD driven by Flutter's dart:js_interop callbacks */}
        <div className="flutter-hud" aria-live="polite">
          <div className="hud-metrics">
            <div className="hud-metric">
              <span className="hud-label">점수</span>
              <span id="flutter-hud-score" className="hud-value">
                {score}
              </span>
            </div>
            <div className="hud-metric">
              <span className="hud-label">최고</span>
              <span id="flutter-hud-best" className="hud-value">
                {bestScore}
              </span>
            </div>
            <div className="hud-metric">
              <span className="hud-label">목숨</span>
              <span id="flutter-hud-lives" className="hud-value">
                {'♥'.repeat(lives)}
                {'♡'.repeat(Math.max(0, 3 - lives))}
              </span>
            </div>
            <div className="hud-metric">
              <span className="hud-label">상태</span>
              <span id="flutter-hud-status" className="hud-status-text">
                {STATUS_LABEL[gameStatus]}
              </span>
            </div>
          </div>

          <div className="hud-controls">
            <div className="speed-toggle" role="group" aria-label="게임 속도 조절">
              <button
                id="flutter-speed-normal"
                type="button"
                className={`step-btn${speedMode === 'normal' ? ' active' : ''}`}
                aria-pressed={speedMode === 'normal'}
                onClick={() => handleSpeedChange('normal')}
                disabled={!isMounted}
              >
                보통
              </button>
              <button
                id="flutter-speed-fast"
                type="button"
                className={`step-btn${speedMode === 'fast' ? ' active' : ''}`}
                aria-pressed={speedMode === 'fast'}
                onClick={() => handleSpeedChange('fast')}
                disabled={!isMounted}
              >
                빠름
              </button>
            </div>
            <button
              id="flutter-host-start"
              type="button"
              className="btn btn-primary btn-compact"
              onClick={handleStartFromHost}
              disabled={!isMounted}
            >
              시작
            </button>
            <button
              id="flutter-host-reset"
              type="button"
              className="btn btn-secondary btn-compact"
              onClick={handleReset}
              disabled={!isMounted}
            >
              리셋
            </button>
            <button
              id="flutter-toggle-expand"
              type="button"
              className="btn btn-secondary btn-compact"
              aria-pressed={isExpanded}
              onClick={() => setIsExpanded((prev) => !prev)}
            >
              {isExpanded ? '축소' : '크게 보기'}
            </button>
          </div>
        </div>

        {/* Stage keeping hostElement mounted in DOM with responsive dimensions */}
        <div className="flutter-stage">
          <div
            ref={hostRef}
            id="flutter-game-host"
            className="flutter-host"
            aria-label="Island Catcher Flutter 게임 캔버스"
          />

          {mountPhase !== 'mounted' && (
            <div className="flutter-launch-overlay">
              <div className="launch-box">
                <p className="launch-kicker">Flutter 3 · CanvasKit Element Embedding</p>
                <h3 className="launch-title">Island Catcher</h3>
                <p className="launch-desc">
                  초기 페이지 로딩을 가볍게 유지하기 위해 버튼 클릭 시점에
                  <code>flutter_bootstrap.js</code>를 로드하고, <code>&lt;div id="flutter-game-host"&gt;</code>
                  안에 <code>iframe</code> 없이 직접 마운트합니다.
                </p>
                <p className="launch-hint">조작법: 마우스 이동 · 터치 드래그 또는 ← → / A · D 키 (Space 시작)</p>
                {mountPhase === 'error' && errorMessage && (
                  <p className="launch-error" role="alert">
                    {errorMessage}
                  </p>
                )}
                <button
                  id="launch-flutter-game"
                  type="button"
                  className="btn btn-primary"
                  onClick={handleMount}
                  disabled={mountPhase === 'loading'}
                >
                  {mountPhase === 'loading' ? 'Flutter 엔진 마운트 중...' : 'Flutter 게임 마운트 & 시작'}
                </button>
              </div>
            </div>
          )}
        </div>
      </div>

      <p className="island-note" style={{ marginTop: '1rem' }}>
        상단의 <strong>점수·목숨·속도 버튼</strong>은 React 아일랜드 영역이며, 아래 캔버스는 Flutter입니다.
        <code>dart:js_interop</code>으로 두 런타임이 실시간으로 상태를 주고받습니다.
      </p>
    </div>
  );
}
