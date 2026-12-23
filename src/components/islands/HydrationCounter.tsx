import { useEffect, useState } from 'react';

const STEPS = [1, 5, 10] as const;

export default function HydrationCounter() {
  const [count, setCount] = useState(0);
  const [step, setStep] = useState<number>(1);
  const [hydratedAt, setHydratedAt] = useState<number | null>(null);

  useEffect(() => {
    setHydratedAt(Math.round(performance.now()));
  }, []);

  return (
    <div className="island-card">
      <div className="island-top">
        <div className="island-tags">
          <span className="tag tag-load">client:load</span>
          <span className="status-pill">
            {hydratedAt === null ? '서버 HTML 렌더링됨' : <>하이드레이션 완료 · <strong>{hydratedAt} ms</strong></>}
          </span>
        </div>
        <span className="status-pill">React 19 Island</span>
      </div>

      <div className="counter-layout">
        <div className="counter-display" aria-live="polite">
          <span className="counter-caption">현재 카운트 값</span>
          <div id="counter-value" className="counter-value">
            {count}
          </div>
        </div>

        <div className="counter-controls">
          <div className="step-group" role="group" aria-label="증감 단위 선택">
            <span className="step-label">증감 단위</span>
            {STEPS.map((value) => (
              <button
                key={value}
                id={`counter-step-${value}`}
                type="button"
                className={`step-btn${step === value ? ' active' : ''}`}
                aria-pressed={step === value}
                onClick={() => setStep(value)}
              >
                ±{value}
              </button>
            ))}
          </div>

          <div className="action-row">
            <button
              id="counter-decrement"
              type="button"
              className="btn btn-secondary"
              onClick={() => setCount((prev) => prev - step)}
            >
              − {step} 감소
            </button>
            <button
              id="counter-increment"
              type="button"
              className="btn btn-primary"
              onClick={() => setCount((prev) => prev + step)}
            >
              + {step} 증가
            </button>
            <button
              id="counter-reset"
              type="button"
              className="btn btn-secondary"
              onClick={() => setCount(0)}
            >
              초기화
            </button>
          </div>

          <p className="island-note">
            이 컴포넌트는 <code>client:load</code>로 마운트되어 초기 페이지 로드 직후
            가장 먼저 JavaScript가 실행됩니다. 첫 화면에서 바로 반응해야 하는 UI에 적합합니다.
          </p>
        </div>
      </div>
    </div>
  );
}
