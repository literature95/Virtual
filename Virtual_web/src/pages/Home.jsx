import { useEffect, useState } from 'react';
import { Link } from 'react-router-dom';
import { api } from '../api/client';
import { useI18n } from '../i18n';
import { normalizeCharacter, getAvatarThumbUrl } from '../lib/character';

export default function Home() {
  const { t } = useI18n();
  const [appInfo, setAppInfo] = useState(null);
  const [chars, setChars] = useState([]);
  const [live, setLive] = useState(false);

  useEffect(() => {
    api.appInfo().then(setAppInfo).catch(() => {});
    api.health().then(() => setLive(true)).catch(() => setLive(false));
    api.characters()
      .then((list) => {
        const raw = list.value ?? list;
        const arr = Array.isArray(raw) ? raw : [];
        setChars(arr.slice(0, 4).map(normalizeCharacter));
      })
      .catch(() => {});
  }, []);

  const capsules = [
    { icon: '◈', label: t('home.capsuleModels'), cls: 'c1' },
    { icon: '☽', label: t('home.capsuleMidnight'), cls: 'c2' },
    { icon: '✦', label: t('home.capsuleLocal'), cls: 'c3' },
    { icon: '⌁', label: t('home.capsuleStream'), cls: 'c4' },
    { icon: '❋', label: t('home.capsuleCards'), cls: 'c5' },
  ];

  const mock = {
    name: t('home.mockName'),
    scene: [t('home.mockScene1'), t('home.mockScene2')],
    lines: [
      { who: 'sys', text: t('home.mockSys') },
      { who: 'ai', text: t('home.mockAi') },
    ],
  };

  const features = [
    { no: '01', title: t('home.feat1Title'), desc: t('home.feat1Desc'), accent: '#7E4DF1' },
    { no: '02', title: t('home.feat2Title'), desc: t('home.feat2Desc'), accent: '#E3756E' },
    { no: '03', title: t('home.feat3Title'), desc: t('home.feat3Desc'), accent: '#34d399' },
    { no: '04', title: t('home.feat4Title'), desc: t('home.feat4Desc'), accent: '#E58029' },
  ];

  return (
    <div className="home">
      {/* ============ HERO ============ */}
      <section className="hero">
        <div className="hero-copy">
          <div className="hero-status reveal">
            <span className={`live-dot ${live ? 'on' : ''}`} />
            <span className="mono">{live ? t('home.liveOnline') : t('home.liveOffline')}</span>
          </div>

          <h1 className="hero-title">
            <span className="reveal r1">{t('home.heroTitle1')}</span>
            <span className="reveal r2">{t('home.heroTitle2')}</span>
          </h1>

          <p className="hero-slogan reveal r3">
            {t('home.heroSlogan')} <em>{t('home.heroSloganEm')}</em> {t('home.heroSloganSub')}
          </p>

          <div className="hero-cta reveal r4" id="download">
            <a className="btn-grad" href="/Virtual_Setup_v1.0.0.exe" download="Virtual_Setup_v1.0.0.exe">
              <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round">
                <rect x="2" y="3" width="20" height="14" rx="2" />
                <line x1="8" y1="21" x2="16" y2="21" />
                <line x1="12" y1="17" x2="12" y2="21" />
              </svg>
              {t('home.downloadWindows')}
            </a>
            <a className="btn-ghost" href="/app-release.apk" download="Virtual-Android.apk">
              <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round">
                <path d="M12 3v12m0 0l-5-5m5 5l5-5" />
                <path d="M4 21h16" />
              </svg>
              {t('home.downloadAndroid')}
            </a>
            <Link className="btn-ghost" to="/characters">
              {t('home.browseCharacters')} <span className="arrow">→</span>
            </Link>
          </div>

          <div className="hero-meta mono reveal r5">
            <span>{appInfo?.name ?? 'Virtual'} v{appInfo?.version ?? '1.0.0'}</span>
            <i>/</i>
            <span>FLUTTER · DART FROG · REACT</span>
          </div>
        </div>

        {/* 漂浮胶囊 + 手机 mockup */}
        <div className="hero-visual">
          {capsules.map((c, i) => (
            <span key={c.cls} className={`capsule ${c.cls} reveal`} style={{ animationDelay: `${0.5 + i * 0.12}s` }}>
              <b>{c.icon}</b> {c.label}
            </span>
          ))}

          <div className="phone reveal r3" role="img" aria-label={t('home.appPreviewAlt')}>
            <div className="phone-notch" />
            <div className="phone-screen">
              <div className="chat-top">
                <span className="chat-menu">≡</span>
                <span className="chat-name">{mock.name}</span>
                <span className="chat-refresh">⟳</span>
              </div>
              <div className="chat-body">
                <div className="chat-scenes">
                  {mock.scene.map((s) => (
                    <span key={s} className="scene-tag mono">{s}</span>
                  ))}
                </div>
                {mock.lines.map((l, i) => (
                  <div key={i} className={`bubble ${l.who}`}>
                    {l.text}
                  </div>
                ))}
              </div>
              <div className="chat-input">
                <span className="plus">＋</span>
                <span className="placeholder">{t('home.mockPlaceholder')}</span>
                <span className="send">↑</span>
              </div>
            </div>
            <div className="phone-glow" />
          </div>
        </div>
      </section>

      {/* ============ FEATURES ============ */}
      <section className="features">
        <div className="features-head">
          <span className="mono section-tag">{t('home.whyTag')}</span>
          <h2>{t('home.whyTitle')}</h2>
        </div>
        <div className="feature-list">
          {features.map((f) => (
            <article className="feature-row" key={f.no} style={{ '--accent': f.accent }}>
              <span className="feature-no mono">{f.no}</span>
              <div className="feature-text">
                <h3>{f.title}</h3>
                <p>{f.desc}</p>
              </div>
            </article>
          ))}
        </div>
      </section>

      {/* ============ CHARACTERS PREVIEW ============ */}
      {chars.length > 0 && (
        <section className="peek">
          <div className="features-head">
            <span className="mono section-tag">{t('home.charTag')}</span>
            <h2>{t('home.charTitle')}</h2>
          </div>
          <div className="peek-grid">
            {chars.map((c) => (
              <Link to="/characters" key={c.id} className="char-card photo peek">
                {c.avatarUrl && (
                  <img
                    className="char-photo"
                    src={c.avatarThumbUrl || c.avatar_thumb_url || getAvatarThumbUrl(c.avatarUrl)}
                    alt={c.name}
                    loading="lazy"
                    decoding="async"
                    onError={(e) => {
                      if (e.currentTarget.src !== c.avatarUrl) {
                        e.currentTarget.src = c.avatarUrl;
                      } else {
                        e.currentTarget.style.display = 'none';
                      }
                    }}
                  />
                )}
                <span className="char-fallback" aria-hidden="true">{c.name.charAt(0)}</span>
                <span className="char-shade" />
                <span className="char-overlay">
                  <h3>{c.name}</h3>
                  <p>{c.description}</p>
                  <span className="peek-tags">
                    {(c.tags ?? []).slice(0, 3).map((tg) => (
                      <span key={tg} className="mono">{tg}</span>
                    ))}
                  </span>
                </span>
              </Link>
            ))}
          </div>
          <Link to="/characters" className="peek-more">
            {t('home.viewAllCharacters')} <span className="arrow">→</span>
          </Link>
        </section>
      )}

      {/* ============ DOWNLOAD BAND ============ */}
      <section className="band">
        <h2>{t('home.bandTitle')}</h2>
        <p>{appInfo?.description ?? t('home.bandDesc')}</p>
        <div style={{ display: 'flex', gap: '12px', justifyContent: 'center', flexWrap: 'wrap' }}>
          <a className="btn-grad big" href="/Virtual_Setup_v1.0.0.exe" download="Virtual_Setup_v1.0.0.exe">
            {t('home.downloadWindows')} <span className="mono">EXE</span>
          </a>
          <a className="btn-ghost big" href="/app-release.apk" download="Virtual-Android.apk">
            {t('home.freeDownloadApk')} <span className="mono">APK</span>
          </a>
        </div>
      </section>
    </div>
  );
}
