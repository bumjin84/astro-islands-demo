import { useEffect, useState } from 'react';

interface PageModule {
  id: string;
  name: string;
  jsKb: number;
  defaultIsland: boolean;
}

const MODULES: PageModule[] = [
  { id: 'hero', name: '히어로 배너', jsKb: 18, defaultIsland: false },
  { id: 'article', name: '문서 본문', jsKb: 24, defaultIsland: false },
  { id: 'nav', name: '네비게이션', jsKb: 16, defaultIsland: false },
  { id: 'counter', name: '인터랙티브 카운터', jsKb: 14, defaultIsland: true },
  { id: 'search', name: '검색 모달', jsKb: 28, defaultIsland: false },
  { id: 'chart', name: '데이터 차트', jsKb: 48, defaultIsland: false },
];

const SPA_BASELINE_KB = MODULES.reduce((sum, mod) => sum + mod.jsKb, 0);

export default function BundleEstimator() {
  const [islandMap, setIslandMap] = useState<Record<string, boolean>>(() =>
    Object.fromEntries(MODULES.map((m) => [m.id, m.defaultIsland]))
  );
  const [hydratedAt, setHydratedAt] = useState<number | null>(null);

  useEffect(() => {
    setHydratedAt(Math.round(performance.now()));
  }, []);

  const astroTotalKb = MODULES.reduce(
    (sum, mod) => sum + (islandMap[mod.id] ? mod.jsKb : 0),
    0
  );
  const savedKb = SPA_BASELINE_KB - astroTotalKb;
  const savedPercent = Math.round((savedKb / SPA_BASELINE_KB) * 100);
  const astroBarWidth = Math.max(
    astroTotalKb > 0 ? 4 : 0,
    Math.round((astroTotalKb / SPA_BASELINE_KB) * 100)
  );

  const toggleModule = (id: string) => {
    setIslandMap((prev) => ({ ...prev, [id]: !prev[id] }));
  };

  const applyPreset = (mode: 'minimal' | 'recommended' | 'all') => {
    setIslandMap(
      Object.fromEntries(
        MODULES.map((m) => {
          if (mode === 'minimal') return [m.id, false];
          if (mode === 'all') return [m.id, true];
          return [m.id, m.id === 'counter' || m.id === 'search'];
        })
      )
    );
  };

  return (
    <div className="island-card">
      <div className="island-top">
        <div className="island-tags">
          <span className="tag tag-idle">client:idle</span>
          <span className="status-pill">
            {hydratedAt === null ? '유휴 시점 대기 중' : <>하이드레이션 완료 · <strong>{hydratedAt} ms</strong></>}
          </span>
        </div>
        <span className="status-pill">Bundle Estimator</span>
      </div>

      <div className="estimator-grid">
        <div className="module-list">
          {MODULES.map((mod) => {
            const isIsland = Boolean(islandMap[mod.id]);
            return (
              <div
                key={mod.id}
                className={`module-row${isIsland ? ' is-island' : ''}`}
              >
                <div className="module-info">
                  <div className="module-name">{mod.name}</div>
                  <div className="module-size">
                    {isIsland ? `React Island (+${mod.jsKb} KB)` : `Static HTML (0 KB / 절감 ${mod.jsKb} KB)`}
                  </div>
                </div>
                <button
                  id={`toggle-module-${mod.id}`}
                  type="button"
                  className={`toggle-btn${isIsland ? ' is-island' : ''}`}
                  aria-pressed={isIsland}
                  onClick={() => toggleModule(mod.id)}
                >
                  {isIsland ? 'React Island' : 'Static HTML'}
                </button>
              </div>
            );
          })}
        </div>

        <aside className="estimator-summary" aria-live="polite">
          <div className="summary-stat">
            <div>
              <div id="bundle-saved-percent" className="summary-saved">
                {savedPercent}% 절감
              </div>
              <div className="summary-saved-label">
                SPA 대비 클라이언트 JS {savedKb} KB 감소
              </div>
            </div>
          </div>

          <div className="bar-group">
            <div className="bar-header">
              <span>Astro Islands</span>
              <span id="bundle-astro-kb">{astroTotalKb} KB</span>
            </div>
            <div className="bar-track">
              <div
                className="bar-fill bar-fill-astro"
                style={{ width: `${astroBarWidth}%` }}
              />
            </div>
          </div>

          <div className="bar-group">
            <div className="bar-header">
              <span>전체 React SPA 기준</span>
              <span>{SPA_BASELINE_KB} KB</span>
            </div>
            <div className="bar-track">
              <div className="bar-fill bar-fill-spa" style={{ width: '100%' }} />
            </div>
          </div>

          <div className="preset-actions">
            <button
              id="preset-minimal"
              type="button"
              className="preset-btn"
              onClick={() => applyPreset('minimal')}
            >
              전체 정적 (0 KB)
            </button>
            <button
              id="preset-recommended"
              type="button"
              className="preset-btn"
              onClick={() => applyPreset('recommended')}
            >
              권장 조합
            </button>
            <button
              id="preset-all"
              type="button"
              className="preset-btn"
              onClick={() => applyPreset('all')}
            >
              전체 아일랜드
            </button>
          </div>

          <p className="island-note" style={{ marginTop: '1rem' }}>
            ※ 각 모듈의 수치는 일반적인 컴포넌트 규모를 반영한 시뮬레이션 기준값({SPA_BASELINE_KB} KB)입니다.
          </p>
        </aside>
      </div>
    </div>
  );
}
