import { useEffect, useState } from 'react';

type Category = 'all' | 'static' | 'eager' | 'lazy';

interface TimelineEntry {
  id: string;
  title: string;
  detail: string;
  category: Exclude<Category, 'all'>;
  startPct: number;
  widthPct: number;
  timeLabel: string;
}

const ENTRIES: TimelineEntry[] = [
  {
    id: 'html-shell',
    title: '정적 HTML 셸 전송',
    detail: 'Header · Hero · Footer',
    category: 'static',
    startPct: 2,
    widthPct: 16,
    timeLabel: '0 ms JS',
  },
  {
    id: 'overview-section',
    title: 'StaticOverview.astro',
    detail: '비교 표 및 안내 섹션',
    category: 'static',
    startPct: 6,
    widthPct: 14,
    timeLabel: '0 ms JS',
  },
  {
    id: 'counter-island',
    title: 'HydrationCounter.tsx',
    detail: 'client:load · 즉시 실행',
    category: 'eager',
    startPct: 20,
    widthPct: 18,
    timeLabel: '즉시 로드',
  },
  {
    id: 'estimator-island',
    title: 'BundleEstimator.tsx',
    detail: 'client:idle · 유휴 시점 실행',
    category: 'lazy',
    startPct: 44,
    widthPct: 22,
    timeLabel: '유휴 시점',
  },
  {
    id: 'timeline-island',
    title: 'LazyTimelineIsland.tsx',
    detail: 'client:visible · 스크롤 진입 시 실행',
    category: 'lazy',
    startPct: 72,
    widthPct: 24,
    timeLabel: '뷰포트 진입',
  },
];

const FILTERS: { id: Category; label: string }[] = [
  { id: 'all', label: '전체' },
  { id: 'static', label: '정적 HTML' },
  { id: 'eager', label: '즉시 하이드레이션' },
  { id: 'lazy', label: '지연 하이드레이션' },
];

export default function LazyTimelineIsland() {
  const [filter, setFilter] = useState<Category>('all');
  const [hydratedMs, setHydratedMs] = useState<number | null>(null);

  useEffect(() => {
    setHydratedMs(Math.round(performance.now()));
  }, []);

  const visibleEntries =
    filter === 'all' ? ENTRIES : ENTRIES.filter((e) => e.category === filter);

  const formattedSeconds =
    hydratedMs !== null ? (hydratedMs / 1000).toFixed(2) : null;

  return (
    <div className="island-card">
      <div className="island-top">
        <div className="island-tags">
          <span className="tag tag-visible">client:visible</span>
          <span className="status-pill" id="lazy-hydrated-time">
            {hydratedMs === null ? (
              '뷰포트 진입 대기 중'
            ) : (
              <>
                뷰포트 진입 후 하이드레이션 · <strong>{formattedSeconds}s ({hydratedMs} ms)</strong>
              </>
            )}
          </span>
        </div>
        <span className="status-pill">IntersectionObserver</span>
      </div>

      <p className="spacer-hint">
        이 아일랜드는 페이지 하단에 배치되어 초기 로드 시 JavaScript를 내려받지 않습니다.
        스크롤해서 이 섹션이 화면에 보이는 순간 Astro가 모듈을 불러와 마운트합니다.
      </p>

      <div className="filter-row" role="group" aria-label="타임라인 필터">
        {FILTERS.map((item) => (
          <button
            key={item.id}
            id={`timeline-filter-${item.id}`}
            type="button"
            className={`filter-btn${filter === item.id ? ' active' : ''}`}
            aria-pressed={filter === item.id}
            onClick={() => setFilter(item.id)}
          >
            {item.label}
          </button>
        ))}
      </div>

      <div className="timeline-list">
        {visibleEntries.map((entry) => (
          <div key={entry.id} className="timeline-item">
            <div>
              <div className="timeline-title">{entry.title}</div>
              <div className="timeline-sub">{entry.detail}</div>
            </div>
            <div className="timeline-track" aria-hidden="true">
              <div
                className={`timeline-bar ${entry.category}`}
                style={{ left: `${entry.startPct}%`, width: `${entry.widthPct}%` }}
              />
            </div>
            <div className="timeline-time">{entry.timeLabel}</div>
          </div>
        ))}
      </div>
    </div>
  );
}
