import { useEffect, useMemo, useState } from 'react';
import { Link, useSearchParams } from 'react-router-dom';
import { api } from '../api/client';
import { useAuth } from '../state/auth';
import { useAuthDialog } from '../components/AuthDialog';
import { useConfirm } from '../components/ConfirmDialog';
import CharacterEditorModal from '../components/CharacterEditorModal';
import { normalizeCharacter, getAvatarThumbUrl } from '../lib/character';
import { useI18n } from '../i18n';

// 每页 30 张（一行 6 个 × 5 行）；列数由 CSS 控制，随屏宽自适应。
const PER_PAGE = 30;

// ── 简介预处理（与 App 端 CharacterCoverCard.coverSummaryOf 对齐）──
// 角色卡 description 多为「字段名：值」结构化文本（姓名 / 年龄 / 身份 / …）。
// 值不足 20 字的视为元信息丢弃，只取最长的一段作为封面简介；无字段结构则
// 退化为连贯文本。字段名限定 ≤4 字，避免把「这件事很重要：…」误判为字段行。
const FIELD_LINE = /^[^：:\n]{1,4}[：:]\s*(.+)$/;
const MIN_PARAGRAPH = 20;
const flatten = (s) => s.replace(/\s+/g, ' ').trim();

function coverSummaryOf(description) {
  const text = (description ?? '').trim();
  if (!text) return '';
  const paragraphs = [];
  const prose = [];
  for (const raw of text.split('\n')) {
    const line = raw.trim();
    if (!line) continue;
    const m = FIELD_LINE.exec(line);
    if (!m) {
      prose.push(line);
      continue;
    }
    const value = m[1].trim();
    if (value.length >= MIN_PARAGRAPH) paragraphs.push(value);
  }
  if (paragraphs.length) {
    return flatten(paragraphs.reduce((a, b) => (b.length > a.length ? b : a)));
  }
  if (prose.length) return flatten(prose.join(' '));
  return '';
}

function matchesQuery(c, q) {
  if (!q) return true;
  const hay = [c.name, c.description, c.creator, ...(c.tags ?? [])]
    .filter(Boolean)
    .join(' ')
    .toLowerCase();
  return hay.includes(q);
}

function hasAnyTag(c, tags) {
  if (!tags || tags.length === 0) return true;
  const set = new Set(c.tags ?? []);
  return tags.some((t) => set.has(t));
}

export default function Characters() {
  const { user, ready } = useAuth();
  const { openAuth } = useAuthDialog();
  const confirm = useConfirm();
  const { t } = useI18n();
  const [chars, setChars] = useState([]);
  const [selected, setSelected] = useState(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState(null);

  const [input, setInput] = useState('');
  const [query, setQuery] = useState('');
  const [page, setPage] = useState(1);
  const [activeTags, setActiveTags] = useState([]); // 多选（OR）
  const [sort, setSort] = useState('new'); // 'new' | 'hot'
  const [expandedTags, setExpandedTags] = useState(false);

  // 角色卡可视化编辑 / 上传弹窗状态
  const [editorTarget, setEditorTarget] = useState(null);
  const [manageOpen, setManageOpen] = useState(false);
  const [delBusy, setDelBusy] = useState(false);
  const [greetingTab, setGreetingTab] = useState(0);
  const [copiedJson, setCopiedJson] = useState(false);
  const [detailTab, setDetailTab] = useState('persona');
  const [notesLang, setNotesLang] = useState('default');
  const [bookSearch, setBookSearch] = useState('');
  const [expandedEntries, setExpandedEntries] = useState({});
  const [copiedPrompt, setCopiedPrompt] = useState('');
  const [copiedGreeting, setCopiedGreeting] = useState(false);

  function normalize(list) {
    const arr = Array.isArray(list) ? list : list?.value ?? [];
    return arr.map(normalizeCharacter);
  }

  function load() {
    setLoading(true);
    api.characters()
      .then((list) => {
        setChars(normalize(list));
        setLoading(false);
      })
      .catch((e) => {
        setError(e.message);
        setLoading(false);
      });
  }

  useEffect(() => {
    load();
  }, []);

  // /characters?upload=1：创作者中心「创建角色卡」直达上传与编辑可视化弹层
  const [params] = useSearchParams();
  useEffect(() => {
    if (!ready) return;
    if (params.get('upload') === '1') {
      if (user) {
        setEditorTarget({
          id: null,
          name: '',
          creator: user?.nickname || '',
          character_version: '1.0',
          published: true,
        });
      } else {
        openAuth('login');
      }
    }
  }, [params, ready, user]); // eslint-disable-line react-hooks/exhaustive-deps

  useEffect(() => {
    if (!selected?.id) return;
    let active = true;
    api.character(selected.id)
      .then((full) => {
        if (!active) return;
        const raw = full?.value ?? full;
        setSelected(normalizeCharacter(raw));
      })
      .catch(() => {});
    return () => { active = false; };
  }, [selected?.id]); // eslint-disable-line react-hooks/exhaustive-deps

  useEffect(() => {
    setGreetingTab(0);
    setCopiedJson(false);
    setDetailTab('persona');
    setNotesLang('default');
    setBookSearch('');
    setExpandedEntries({});
    setCopiedPrompt('');
    setCopiedGreeting(false);
  }, [selected?.id]);

  useEffect(() => {
    document.body.style.overflow = selected || editorTarget ? 'hidden' : '';
    return () => { document.body.style.overflow = ''; };
  }, [selected, editorTarget]);

  // 切换选中卡时收起管理面板
  useEffect(() => {
    setManageOpen(false);
  }, [selected?.id]);

  // 标签词表（按出现频次降序，再按名称）
  const allTags = useMemo(() => {
    const freq = new Map();
    for (const c of chars) for (const t of c.tags ?? []) freq.set(t, (freq.get(t) || 0) + 1);
    return [...freq.entries()]
      .sort((a, b) => b[1] - a[1] || a[0].localeCompare(b[0]))
      .map((e) => e[0]);
  }, [chars]);

  // 全量客户端筛选 + 排序（列表接口一次性返回全部角色卡）
  const filtered = useMemo(() => {
    const q = query.trim().toLowerCase();
    const list = chars.filter((c) => matchesQuery(c, q) && hasAnyTag(c, activeTags));
    const sorted = [...list];
    if (sort === 'hot') {
      sorted.sort((a, b) => (b.popularity || 0) - (a.popularity || 0));
    } else {
      sorted.sort(
        (a, b) =>
          (b.updatedAt || '').localeCompare(a.updatedAt || '') ||
          String(b.id).localeCompare(String(a.id)),
      );
    }
    return sorted;
  }, [chars, query, activeTags, sort]);

  const totalPages = Math.max(1, Math.ceil(filtered.length / PER_PAGE));
  const current = Math.min(page, totalPages);
  const pageItems = filtered.slice((current - 1) * PER_PAGE, current * PER_PAGE);

  const submitSearch = (e) => {
    e.preventDefault();
    setQuery(input);
    setPage(1);
  };

  const toggleTag = (tTag) => {
    setActiveTags((prev) => (prev.includes(tTag) ? prev.filter((x) => x !== tTag) : [...prev, tTag]));
    setPage(1);
  };
  const clearTags = () => {
    setActiveTags([]);
    setPage(1);
  };

  const handleTagWheel = (e) => {
    if (e.deltaY !== 0 && !expandedTags) {
      e.currentTarget.scrollLeft += e.deltaY;
    }
  };

  // 页码序列（首尾固定 + 当前页附近窗口，其余省略为 …）
  const pageNumbers = useMemo(() => {
    const win = 2;
    const out = [];
    for (let p = 1; p <= totalPages; p++) {
      if (p === 1 || p === totalPages || (p >= current - win && p <= current + win)) {
        out.push(p);
      } else if (out[out.length - 1] !== '…') {
        out.push('…');
      }
    }
    return out;
  }, [totalPages, current]);

  // ── 角色卡编辑 / 上传可视化弹层处理 ──
  const openUpload = () => {
    if (!user) {
      openAuth('login');
      return;
    }
    setEditorTarget({
      id: null,
      name: '',
      creator: user?.nickname || '',
      character_version: '1.0',
      published: true,
    });
  };

  const startEdit = () => {
    if (!selected) return;
    setEditorTarget(selected);
  };

  const handleEditorSaved = (updatedCard) => {
    setEditorTarget(null);
    load();
    if (selected && updatedCard && String(selected.id) === String(updatedCard.id)) {
      setSelected((prev) => ({
        ...prev,
        ...normalizeCharacter(updatedCard),
      }));
    }
  };

  // 删除自己的角色卡（后端校验发布者身份）
  const onDelete = async () => {
    if (!selected?.id || delBusy) return;
    const ok = await confirm({
      title: '删除角色卡',
      message: t('characters.deleteConfirm', { name: selected.name }),
      confirmText: '确认删除',
      danger: true,
    });
    if (!ok) return;
    setDelBusy(true);
    try {
      await api.deleteCharacter(String(selected.id));
      setManageOpen(false);
      setSelected(null);
      await load();
    } catch (err) {
      await confirm.alert({
        title: '删除失败',
        message: err.message || t('characters.deleteFailed'),
      });
    } finally {
      setDelBusy(false);
    }
  };

  // 切换自己角色卡的发布状态（下架/发布）
  const onTogglePublish = async () => {
    if (!selected?.id || delBusy) return;
    const isPub = selected.published !== false;
    const actionText = isPub ? '下架到草稿箱' : '发布到社区';
    const confirmMsg = isPub
      ? `确定要下架「${selected.name}」吗？\n下架后将转为私有草稿移入草稿箱，社区广场中将不再公开展示。`
      : `确定要发布「${selected.name}」到社区广场吗？\n发布后所有人均可探索与对话。`;
    const ok = await confirm({
      title: actionText,
      message: confirmMsg,
      confirmText: isPub ? '确认下架' : '立即发布',
      danger: isPub,
    });
    if (!ok) return;
    setDelBusy(true);
    try {
      await api.setCharacterPublished(String(selected.id), !isPub);
      setSelected((prev) => ({
        ...prev,
        published: !isPub,
      }));
      await load();
    } catch (err) {
      await confirm.alert({
        title: `${actionText}失败`,
        message: err.message || `${actionText}失败`,
      });
    } finally {
      setDelBusy(false);
    }
  };

  const onCopyJson = () => {
    if (!selected) return;
    const exportCard = {
      spec: 'chara_card_v2',
      spec_version: '2.0',
      data: {
        name: selected.name,
        description: selected.description,
        personality: selected.personality,
        scenario: selected.scenario,
        first_mes: selected.first_mes,
        mes_example: selected.mes_example,
        creator_notes: selected.creator_notes,
        system_prompt: selected.system_prompt,
        post_history_instructions: selected.post_history_instructions,
        tags: selected.tags,
        creator: selected.creator,
        character_version: selected.character_version,
        alternate_greetings: selected.alternate_greetings,
        character_book: selected.character_book,
        extensions: selected.extensions,
        creator_notes_multilingual: selected.creator_notes_multilingual,
        thought_pattern: selected.thought_pattern,
        source: selected.source,
        assets: selected.assets,
      },
    };
    navigator.clipboard.writeText(JSON.stringify(exportCard, null, 2)).then(() => {
      setCopiedJson(true);
      setTimeout(() => setCopiedJson(false), 2000);
    });
  };

  const isAuthor = Boolean(
    user && selected && (
      (selected.authorUserId && String(selected.authorUserId).toLowerCase() === String(user.id).toLowerCase()) ||
      (selected.author_user_id && String(selected.author_user_id).toLowerCase() === String(user.id).toLowerCase())
    )
  );

  const allGreetings = useMemo(() => {
    if (!selected) return [];
    const list = [];
    if (selected.first_mes && typeof selected.first_mes === 'string' && selected.first_mes.trim()) {
      list.push({ text: selected.first_mes, label: t('characters.primaryGreeting'), isGroup: false });
    }
    const altList = Array.isArray(selected.alternate_greetings) ? selected.alternate_greetings : [];
    altList.forEach((g, idx) => {
      if (typeof g === 'string' && g.trim()) {
        list.push({ text: g, label: t('characters.altGreetingTab', { index: idx + 1 }), isGroup: false });
      }
    });
    const groupGreetings = Array.isArray(selected.group_only_greetings)
      ? selected.group_only_greetings
      : Array.isArray(selected.extensions?.group_only_greetings)
        ? selected.extensions.group_only_greetings
        : [];
    groupGreetings.forEach((g, idx) => {
      if (typeof g === 'string' && g.trim()) {
        list.push({ text: g, label: t('characters.groupGreetingTab', { index: idx + 1 }), isGroup: true });
      }
    });
    return list;
  }, [selected, t]);

  const activeGreetingText = allGreetings[greetingTab]?.text || allGreetings[0]?.text || '';
  const totalGreetingsCount = allGreetings.length;

  const thoughtPatternText = selected?.thought_pattern || selected?.thoughtPattern || '';

  const availableNotesLangs = useMemo(() => {
    if (!selected) return ['default'];
    const multi = selected.creator_notes_multilingual || {};
    const keys = Object.keys(multi).filter((k) => typeof multi[k] === 'string' && multi[k].trim());
    return ['default', ...keys];
  }, [selected]);

  const displayedNotesText = useMemo(() => {
    if (!selected) return '';
    if (notesLang === 'default') {
      return selected.creator_notes || '';
    }
    return selected.creator_notes_multilingual?.[notesLang] || selected.creator_notes || '';
  }, [selected, notesLang]);

  const totalBookEntriesCount = Array.isArray(selected?.character_book?.entries)
    ? selected.character_book.entries.length
    : 0;

  const filteredBookEntries = useMemo(() => {
    if (!selected?.character_book || !Array.isArray(selected.character_book.entries)) return [];
    const entries = selected.character_book.entries;
    if (!bookSearch.trim()) return entries;
    const q = bookSearch.trim().toLowerCase();
    return entries.filter((e) => {
      const comment = String(e.comment || e.name || '').toLowerCase();
      const content = String(e.content || '').toLowerCase();
      const keys = Array.isArray(e.keys) ? e.keys.join(' ').toLowerCase() : '';
      return comment.includes(q) || content.includes(q) || keys.includes(q);
    });
  }, [selected?.character_book, bookSearch]);

  const onCopyPrompt = (type, text) => {
    if (!text) return;
    navigator.clipboard.writeText(text).then(() => {
      setCopiedPrompt(type);
      setTimeout(() => setCopiedPrompt(''), 2000);
    });
  };

  const onCopyGreeting = (text) => {
    if (!text) return;
    navigator.clipboard.writeText(text).then(() => {
      setCopiedGreeting(true);
      setTimeout(() => setCopiedGreeting(false), 2000);
    });
  };

  const filterActive = query.trim().length > 0 || activeTags.length > 0;

  return (
    <div className="characters-page">
      {/* 顶部标题行：单行排版（标题 + 描述 + 计数） */}
      <header className="page-head char-head-row">
        <h1>{t('characters.title')}</h1>
        <p className="char-head-desc">
          <span>{t('characters.headerDesc')}</span>
          {!loading && chars.length > 0 && (
            <span className="char-head-count">
              {' · '}
              {filterActive
                ? t('characters.matchCount', { match: filtered.length, total: chars.length })
                : t('characters.totalCount', { total: chars.length })}
            </span>
          )}
        </p>
      </header>

      {/* 综合控制栏：排序 + 搜索 + 上传 */}
      <div className="char-control-bar">
        <div className="char-control-left">
          <div className="seg" role="tablist" aria-label="排序方式">
            <button
              type="button"
              role="tab"
              aria-selected={sort === 'new'}
              className={sort === 'new' ? 'active' : ''}
              onClick={() => setSort('new')}
            >
              {t('characters.sortNew')}
            </button>
            <button
              type="button"
              role="tab"
              aria-selected={sort === 'hot'}
              className={sort === 'hot' ? 'active' : ''}
              onClick={() => setSort('hot')}
            >
              {t('characters.sortHot')}
            </button>
          </div>
        </div>

        <form className="char-search-box" onSubmit={submitSearch} role="search">
          <span className="search-ico" aria-hidden="true">
            <svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round">
              <circle cx="11" cy="11" r="7" />
              <path d="M21 21l-4.3-4.3" />
            </svg>
          </span>
          <input
            type="search"
            value={input}
            onChange={(e) => setInput(e.target.value)}
            placeholder={t('characters.searchPlaceholder')}
            aria-label={t('characters.searchPlaceholder')}
          />
          {input && (
            <button
              type="button"
              className="search-clear-btn"
              onClick={() => {
                setInput('');
                setQuery('');
                setPage(1);
              }}
              aria-label="清空搜索"
              title="清空"
            >
              ×
            </button>
          )}
          <button type="submit" className="search-btn">{t('characters.searchBtn')}</button>
        </form>

        <div className="char-control-right">
          <button
            type="button"
            className="upload-btn"
            onClick={openUpload}
            title={user ? t('characters.uploadTip') : t('characters.uploadLoginTip')}
          >
            <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">
              <path d="M12 16V4M7 9l5-5 5 5" />
              <path d="M5 20h14" />
            </svg>
            {t('characters.uploadCard')}
          </button>
        </div>
      </div>

      {/* 标签栏：单行横向滑动，支持展开/收起全部标签 */}
      {allTags.length > 0 && (
        <div className={`char-tags-bar ${expandedTags ? 'is-expanded' : ''}`}>
          <div
            className="char-tags-scroll"
            onWheel={handleTagWheel}
          >
            <button
              type="button"
              className={`tag-chip ${activeTags.length === 0 ? 'active' : ''}`}
              onClick={clearTags}
            >
              {t('characters.allTags')}
            </button>
            {allTags.map((tTag) => (
              <button
                type="button"
                key={tTag}
                className={`tag-chip ${activeTags.includes(tTag) ? 'active' : ''}`}
                onClick={() => toggleTag(tTag)}
              >
                {tTag}
              </button>
            ))}
          </div>

          {allTags.length > 8 && (
            <button
              type="button"
              className="tag-expand-btn"
              onClick={() => setExpandedTags(!expandedTags)}
              aria-label={expandedTags ? t('characters.collapseTags') : t('characters.expandTags')}
            >
              <span>{expandedTags ? t('characters.collapseTags') : `${t('characters.expandTags')} (${allTags.length})`}</span>
              <svg
                width="13"
                height="13"
                viewBox="0 0 24 24"
                fill="none"
                stroke="currentColor"
                strokeWidth="2.2"
                strokeLinecap="round"
                strokeLinejoin="round"
                style={{
                  transform: expandedTags ? 'rotate(180deg)' : 'none',
                  transition: 'transform 0.22s ease',
                }}
              >
                <path d="M6 9l6 6 6-6" />
              </svg>
            </button>
          )}
        </div>
      )}

      {loading && (
        <div className="loading mono">
          <span className="live-dot on" /> {t('characters.loadingChars')}
        </div>
      )}
      {error && <div className="error-tip mono">LOAD FAILED · {error}</div>}

      {!loading && !error && (
        <>
          {(filterActive || totalPages > 1) && (
            <div className="char-meta-bar">
              <div className="char-count mono">
                {totalPages > 1 && (
                  <span className="char-page-sub">{t('characters.pageInfo', { current, total: totalPages }).replace(/^[ ·]+/, '')}</span>
                )}
              </div>

              {filterActive && (
                <button
                  type="button"
                  className="char-clear-filter mono"
                  onClick={() => {
                    setInput('');
                    setQuery('');
                    clearTags();
                  }}
                >
                  <svg width="12" height="12" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2">
                    <path d="M18 6L6 18M6 6l12 12" />
                  </svg>
                  {t('characters.clearFilters')}
                </button>
              )}
            </div>
          )}

          {pageItems.length === 0 ? (
            <div className="char-empty mono">{t('characters.emptyList')}</div>
          ) : (
            <div className="char-grid">
              {pageItems.map((c, i) => {
                const summary = coverSummaryOf(c.description) || c.description || c.personality;
                const avatar = c.avatar_url || c.avatarUrl;
                const avatarThumb = c.avatar_thumb_url || c.avatarThumbUrl || getAvatarThumbUrl(avatar);
                return (
                  <button
                    key={c.id}
                    type="button"
                    className="char-tile"
                    style={{ '--d': `${Math.min(i, 12) * 45}ms` }}
                    onClick={() => setSelected(c)}
                    title={c.name}
                  >
                    <span className="fallback-cover" aria-hidden="true">{c.name?.charAt(0)}</span>
                    {avatar && (
                      <img
                        className="char-cover"
                        src={avatarThumb}
                        alt={c.name}
                        loading="lazy"
                        decoding="async"
                        onError={(e) => {
                          if (e.currentTarget.src !== avatar) {
                            e.currentTarget.src = avatar;
                          } else {
                            e.currentTarget.style.display = 'none';
                          }
                        }}
                      />
                    )}
                    <span className="tile-shade" />
                    {(c.tags ?? []).length > 0 && (
                      <span className="tile-chip">{c.tags[0]}</span>
                    )}
                    <span className="tile-body">
                      <h3>{c.name}</h3>
                      {summary && <p>{summary}</p>}
                    </span>
                  </button>
                );
              })}
            </div>
          )}

          {totalPages > 1 && (
            <nav className="pager" aria-label="分页">
              <button
                type="button"
                onClick={() => setPage(current - 1)}
                disabled={current <= 1}
              >
                {t('common.prevPage')}
              </button>
              {pageNumbers.map((p, idx) =>
                p === '…' ? (
                  <span key={`e${idx}`} className="pager-ellipsis">…</span>
                ) : (
                  <button
                    type="button"
                    key={p}
                    className={p === current ? 'active' : ''}
                    onClick={() => setPage(p)}
                  >
                    {p}
                  </button>
                )
              )}
              <button
                type="button"
                onClick={() => setPage(current + 1)}
                disabled={current >= totalPages}
              >
                {t('common.nextPage')}
              </button>
            </nav>
          )}
        </>
      )}

      {selected && (
        <div className="veil" onClick={() => setSelected(null)}>
          <article className="sheet char-detail-sheet" onClick={(e) => e.stopPropagation()}>
            <button className="sheet-close" onClick={() => setSelected(null)} aria-label={t('common.close')}>×</button>

            {/* 顶部 Hero 区域 */}
            <div className="char-detail-hero">
              <div className="char-detail-cover">
                {(selected.avatar_url || selected.avatarUrl) ? (
                  <img
                    src={selected.avatar_url || selected.avatarUrl}
                    alt={selected.name}
                    onError={(e) => {
                      e.currentTarget.style.display = 'none';
                    }}
                  />
                ) : null}
                <span className="char-detail-letter" aria-hidden="true">
                  {selected.name?.charAt(0)}
                </span>
                <span className="char-detail-version mono">
                  v{selected.character_version || selected.characterVersion || '1.0'}
                </span>
                {selected.published === false && (
                  <span className="char-draft-badge mono">草稿</span>
                )}
              </div>

              <div className="char-detail-info">
                <div className="char-title-row">
                  <h2>{selected.name}</h2>
                  {selected.creator && (
                    <span className="char-creator-badge mono">by {selected.creator}</span>
                  )}
                </div>

                <div className="peek-tags">
                  {(selected.tags ?? []).map((tTag) => (
                    <span key={tTag} className="mono">{tTag}</span>
                  ))}
                </div>

                <div className="char-actions-bar">
                  {/* 原作者核心操作：编辑角色卡 */}
                  {isAuthor && (
                    <button
                      type="button"
                      className="char-action-btn primary-action"
                      onClick={startEdit}
                      title={t('characters.editTitle')}
                    >
                      <svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">
                        <path d="M11 4H4a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h14a2 2 0 0 0 2-2v-7" />
                        <path d="M18.5 2.5a2.121 2.121 0 0 1 3 3L12 15l-4 1 1-4 9.5-9.5z" />
                      </svg>
                      {t('characters.editTitle')}
                    </button>
                  )}

                  <button
                    type="button"
                    className={`char-action-btn ${copiedJson ? 'active' : ''}`}
                    onClick={onCopyJson}
                  >
                    <svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">
                      <rect x="9" y="9" width="13" height="13" rx="2" ry="2" />
                      <path d="M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1" />
                    </svg>
                    {copiedJson ? t('characters.copiedCardData') : t('characters.copyCardData')}
                  </button>

                  <button
                    type="button"
                    className="char-action-btn"
                    onClick={() => {
                      navigator.clipboard.writeText(String(selected.id));
                      confirm.alert(t('common.copied'));
                    }}
                  >
                    {t('characters.copyId')}
                  </button>

                  {selected.popularity > 0 && (
                    <span className="char-popularity-badge mono">
                      🔥 {selected.popularity}
                    </span>
                  )}
                </div>

                {/* 作者条：昵称+头像跳转创作者主页；管理面板（删除） */}
                {(selected.authorUserId || isAuthor) && (
                  <div className="char-author-row">
                    {selected.authorUserId && (
                      <Link
                        className="char-author-chip"
                        to={`/u/${selected.authorUserId}`}
                        onClick={() => setSelected(null)}
                        title={t('characters.authorProfile')}
                      >
                        <span className="bubble-avatar sm">
                          {selected.authorAvatar ? (
                            <img
                              src={selected.authorAvatar}
                              alt=""
                              onError={(e) => {
                                e.currentTarget.style.display = 'none';
                              }}
                            />
                          ) : (
                            <span>{(selected.authorNickname || '?').charAt(0).toUpperCase()}</span>
                          )}
                        </span>
                        <span className="char-author-meta">
                          <span className="char-author-label mono">{t('characters.authorLabel')}</span>
                          <span className="char-author-name">{selected.authorNickname || t('characters.authorAnonymous')}</span>
                        </span>
                        <span className="char-author-arrow">→</span>
                      </Link>
                    )}
                    {isAuthor && (
                      <div className="char-owner-actions">
                        <button
                          type="button"
                          className="btn-ghost"
                          onClick={() => setManageOpen((v) => !v)}
                        >
                          {t('characters.manage')}
                        </button>
                      </div>
                    )}
                  </div>
                )}

                {manageOpen && isAuthor && (
                  <div className="char-manage-row">
                    <span className="char-manage-hint mono">{t('characters.deleteHint')}</span>
                    <div style={{ display: 'flex', gap: '8px', alignItems: 'center' }}>
                      <button
                        type="button"
                        className="char-warn-btn"
                        onClick={onTogglePublish}
                        disabled={delBusy}
                      >
                        {delBusy ? '处理中…' : selected.published !== false ? '下架到草稿箱' : '发布到社区'}
                      </button>
                      <button
                        type="button"
                        className="char-danger-btn"
                        onClick={onDelete}
                        disabled={delBusy}
                      >
                        {delBusy ? t('characters.deleting') : t('characters.deleteBtn')}
                      </button>
                    </div>
                  </div>
                )}

                {selected.description && (
                  <p className="char-detail-brief">{selected.description}</p>
                )}
              </div>
            </div>

            {/* 4 个子标签页导航 */}
            <div className="char-detail-nav-tabs" role="tablist">
              <button
                type="button"
                role="tab"
                aria-selected={detailTab === 'persona'}
                className={`char-detail-nav-tab ${detailTab === 'persona' ? 'active' : ''}`}
                onClick={() => setDetailTab('persona')}
              >
                📖 {t('characters.tabPersona')}
              </button>
              <button
                type="button"
                role="tab"
                aria-selected={detailTab === 'dialogue'}
                className={`char-detail-nav-tab ${detailTab === 'dialogue' ? 'active' : ''}`}
                onClick={() => setDetailTab('dialogue')}
              >
                💬 {t('characters.tabDialogue')}
                {totalGreetingsCount > 1 && (
                  <span className="char-tab-badge mono">{totalGreetingsCount}</span>
                )}
              </button>
              <button
                type="button"
                role="tab"
                aria-selected={detailTab === 'book'}
                className={`char-detail-nav-tab ${detailTab === 'book' ? 'active' : ''}`}
                onClick={() => setDetailTab('book')}
              >
                📚 {t('characters.tabBook')}
                {totalBookEntriesCount > 0 && (
                  <span className="char-tab-badge mono">{totalBookEntriesCount}</span>
                )}
              </button>
              <button
                type="button"
                role="tab"
                aria-selected={detailTab === 'advanced'}
                className={`char-detail-nav-tab ${detailTab === 'advanced' ? 'active' : ''}`}
                onClick={() => setDetailTab('advanced')}
              >
                ⚙️ {t('characters.tabAdvanced')}
              </button>
            </div>

            <div className="char-detail-body">
              {/* Tab 1: 设定与背景 */}
              {detailTab === 'persona' && (
                <div className="char-tab-content">
                  {/* 思考模式 / 认知推理规则 */}
                  <section className="sheet-sec">
                    <div className="char-thought-card">
                      <div className="char-thought-header">
                        <div className="char-thought-title">
                          <span className="char-thought-icon">🧠</span>
                          <h4>{t('characters.thoughtPattern')}</h4>
                          <span className="char-thought-badge mono">&lt;think&gt; Protocol</span>
                        </div>
                      </div>
                      {thoughtPatternText ? (
                        <div className="char-thought-content">
                          <pre className="mono">{thoughtPatternText}</pre>
                        </div>
                      ) : (
                        <div className="char-empty-tip mono">
                          {t('characters.thoughtPatternEmpty')}
                        </div>
                      )}
                    </div>
                  </section>

                  {/* 性格设定 */}
                  {selected.personality && (
                    <section className="sheet-sec">
                      <h4 className="mono">// {t('characters.personality')}</h4>
                      <div className="sheet-quote" style={{ fontStyle: 'normal' }}>
                        {selected.personality}
                      </div>
                    </section>
                  )}

                  {/* 场景设定 */}
                  {selected.scenario && (
                    <section className="sheet-sec">
                      <h4 className="mono">// {t('characters.scenario')}</h4>
                      <div className="sheet-quote" style={{ fontStyle: 'normal' }}>
                        {selected.scenario}
                      </div>
                    </section>
                  )}

                  {/* 创作者寄语（支持多语言切换） */}
                  {(selected.creator_notes || (selected.creator_notes_multilingual && Object.keys(selected.creator_notes_multilingual).length > 0)) && (
                    <section className="sheet-sec">
                      <div className="char-notes-header">
                        <h4 className="mono">// {t('characters.creatorNotes')}</h4>
                        {availableNotesLangs.length > 1 && (
                          <div className="char-notes-lang-pills">
                            {availableNotesLangs.map((lang) => (
                              <button
                                key={lang}
                                type="button"
                                className={`char-lang-pill ${notesLang === lang ? 'active' : ''}`}
                                onClick={() => setNotesLang(lang)}
                              >
                                {lang === 'default' ? 'Default' : lang.toUpperCase()}
                              </button>
                            ))}
                          </div>
                        )}
                      </div>
                      <div className="sheet-quote" style={{ fontStyle: 'normal', borderColor: '#e58029' }}>
                        {displayedNotesText}
                      </div>
                    </section>
                  )}

                  {/* 来源归属 (Source Attribution) */}
                  {selected.source && selected.source.length > 0 && (
                    <section className="sheet-sec">
                      <h4 className="mono">// SOURCE ATTRIBUTION</h4>
                      <div className="char-source-list">
                        {selected.source.map((src, i) => {
                          const isUrl = /^https?:\/\//i.test(src.trim());
                          return isUrl ? (
                            <a
                              key={i}
                              href={src.trim()}
                              target="_blank"
                              rel="noreferrer"
                              className="char-source-link mono"
                            >
                              🔗 {src}
                            </a>
                          ) : (
                            <span key={i} className="char-source-badge mono">
                              📌 {src}
                            </span>
                          );
                        })}
                      </div>
                    </section>
                  )}
                </div>
              )}

              {/* Tab 2: 对话与问候 */}
              {detailTab === 'dialogue' && (
                <div className="char-tab-content">
                  {/* 开场白与备选开场白（含群聊专属） */}
                  {allGreetings.length > 0 && (
                    <section className="sheet-sec">
                      <div className="char-sec-header">
                        <h4 className="mono">// GREETING {allGreetings.length > 1 ? `(${allGreetings.length})` : ''}</h4>
                        <button
                          type="button"
                          className="char-copy-mini-btn"
                          onClick={() => onCopyGreeting(activeGreetingText)}
                        >
                          {copiedGreeting ? t('common.copied') : t('characters.copyGreeting')}
                        </button>
                      </div>
                      {allGreetings.length > 1 && (
                        <div className="char-greeting-tabs" role="tablist">
                          {allGreetings.map((gItem, idx) => (
                            <button
                              key={idx}
                              type="button"
                              role="tab"
                              aria-selected={greetingTab === idx}
                              className={`char-greeting-tab ${greetingTab === idx ? 'active' : ''} ${gItem.isGroup ? 'group-pill' : ''}`}
                              onClick={() => setGreetingTab(idx)}
                            >
                              {gItem.label}
                            </button>
                          ))}
                        </div>
                      )}
                      <div className="sheet-quote">{activeGreetingText}</div>
                    </section>
                  )}

                  {/* 示例对话（聊天气泡可视化） */}
                  {selected.example_messages && selected.example_messages.length > 0 ? (
                    <section className="sheet-sec">
                      <h4 className="mono">// {t('characters.exampleMessages')} ({selected.example_messages.length})</h4>
                      <div className="char-dialogues-list">
                        {selected.example_messages.map((m, idx) => {
                          const isUser = m.role?.toLowerCase() === 'user';
                          return (
                            <div key={idx} className={`char-dialogue-item ${isUser ? 'user' : 'char'}`}>
                              <span className="char-dialogue-author mono">
                                {isUser ? '{{user}}' : (m.name || selected.name || '{{char}}')}
                              </span>
                              <div className="char-dialogue-bubble">
                                {m.message}
                              </div>
                            </div>
                          );
                        })}
                      </div>
                    </section>
                  ) : selected.mes_example ? (
                    <section className="sheet-sec">
                      <h4 className="mono">// {t('characters.exampleMessages')}</h4>
                      <pre className="sheet-quote mono">{selected.mes_example}</pre>
                    </section>
                  ) : (
                    <div className="char-empty-tip mono">暂无对话示例</div>
                  )}
                </div>
              )}

              {/* Tab 3: 世界书 */}
              {detailTab === 'book' && (
                <div className="char-tab-content">
                  {selected.character_book ? (
                    <section className="sheet-sec">
                      <div className="char-book-card">
                        <div className="char-book-header">
                          <div className="char-book-title-box">
                            <span className="char-book-icon">📚</span>
                            <span className="char-book-name">
                              {selected.character_book.name || 'Character Book'}
                            </span>
                          </div>
                          <span className="char-book-count mono">
                            {t('characters.entriesCount', { count: totalBookEntriesCount })}
                          </span>
                        </div>
                        {selected.character_book.description && (
                          <p className="char-detail-brief">{selected.character_book.description}</p>
                        )}

                        {totalBookEntriesCount > 0 && (
                          <div className="char-book-search-box">
                            <input
                              type="text"
                              className="char-book-search-input"
                              placeholder={t('characters.bookSearchPlaceholder')}
                              value={bookSearch}
                              onChange={(e) => setBookSearch(e.target.value)}
                            />
                            {bookSearch && (
                              <button
                                type="button"
                                className="char-book-clear-btn"
                                onClick={() => setBookSearch('')}
                              >
                                ✕
                              </button>
                            )}
                          </div>
                        )}

                        <div className="char-book-entries-list">
                          {filteredBookEntries.length > 0 ? (
                            filteredBookEntries.map((entry, idx) => {
                              const entryId = entry.id ?? idx;
                              const isExpanded = expandedEntries[entryId] ?? (idx < 3);
                              const keys = Array.isArray(entry.keys) ? entry.keys : [];
                              return (
                                <div key={entryId} className="char-book-entry-item">
                                  <div
                                    className="char-book-entry-header"
                                    onClick={() => setExpandedEntries((prev) => ({ ...prev, [entryId]: !isExpanded }))}
                                  >
                                    <div className="char-book-entry-title">
                                      <span className="char-book-entry-arrow">{isExpanded ? '▼' : '▶'}</span>
                                      <span className="char-book-entry-comment">
                                        {entry.comment || entry.name || `Entry #${idx + 1}`}
                                      </span>
                                    </div>
                                    <div className="char-book-entry-meta">
                                      {entry.insertion_order != null && (
                                        <span className="char-book-order-pill mono">order: {entry.insertion_order}</span>
                                      )}
                                      {entry.enabled === false && (
                                        <span className="char-book-disabled-pill mono">disabled</span>
                                      )}
                                    </div>
                                  </div>
                                  {keys.length > 0 && (
                                    <div className="char-book-entry-keys">
                                      {keys.map((k, kIdx) => (
                                        <span key={kIdx} className="char-book-key-pill mono">{k}</span>
                                      ))}
                                    </div>
                                  )}
                                  {isExpanded && (
                                    <div className="char-book-entry-content">
                                      <pre className="sheet-quote mono">{entry.content}</pre>
                                    </div>
                                  )}
                                </div>
                              );
                            })
                          ) : (
                            <div className="char-empty-tip mono">
                              {bookSearch ? '没有找到匹配的世界书条目' : '世界书没有条目'}
                            </div>
                          )}
                        </div>
                      </div>
                    </section>
                  ) : (
                    <div className="char-empty-tip mono">
                      {t('characters.bookEmpty')}
                    </div>
                  )}
                </div>
              )}

              {/* Tab 4: 提示词与高级 */}
              {detailTab === 'advanced' && (
                <div className="char-tab-content">
                  {/* 系统设定 */}
                  <section className="sheet-sec">
                    <div className="char-sec-header">
                      <h4 className="mono">// {t('characters.systemPrompt')}</h4>
                      {selected.system_prompt && (
                        <button
                          type="button"
                          className="char-copy-mini-btn"
                          onClick={() => onCopyPrompt('system', selected.system_prompt)}
                        >
                          {copiedPrompt === 'system' ? t('common.copied') : t('characters.copyPrompt')}
                        </button>
                      )}
                    </div>
                    {selected.system_prompt ? (
                      <pre className="sheet-quote mono dark-code">{selected.system_prompt}</pre>
                    ) : (
                      <div className="char-empty-tip mono">未配置独立系统设定</div>
                    )}
                  </section>

                  {/* 后置指令 */}
                  <section className="sheet-sec">
                    <div className="char-sec-header">
                      <h4 className="mono">// {t('characters.postHistoryInstructions')}</h4>
                      {selected.post_history_instructions && (
                        <button
                          type="button"
                          className="char-copy-mini-btn"
                          onClick={() => onCopyPrompt('post', selected.post_history_instructions)}
                        >
                          {copiedPrompt === 'post' ? t('common.copied') : t('characters.copyPrompt')}
                        </button>
                      )}
                    </div>
                    {selected.post_history_instructions ? (
                      <pre className="sheet-quote mono dark-code">{selected.post_history_instructions}</pre>
                    ) : (
                      <div className="char-empty-tip mono">未配置后置指令</div>
                    )}
                  </section>

                  {/* 规范与元信息网格 */}
                  <section className="sheet-sec">
                    <h4 className="mono">// SPECIFICATIONS & EXTENSIONS</h4>
                    <div className="char-spec-grid mono">
                      <div className="char-spec-cell">
                        <span className="char-spec-label">SPEC:</span>
                        <span className="char-spec-val">{selected.spec || 'chara_card_v2 / v3'}</span>
                      </div>
                      <div className="char-spec-cell">
                        <span className="char-spec-label">VERSION:</span>
                        <span className="char-spec-val">v{selected.character_version || '1.0'}</span>
                      </div>
                      <div className="char-spec-cell">
                        <span className="char-spec-label">ASSETS:</span>
                        <span className="char-spec-val">{selected.assets?.length || 0}</span>
                      </div>
                      <div className="char-spec-cell">
                        <span className="char-spec-label">UPDATED:</span>
                        <span className="char-spec-val">{selected.updated_at ? new Date(selected.updated_at).toLocaleDateString() : 'N/A'}</span>
                      </div>
                    </div>
                    {selected.extensions && Object.keys(selected.extensions).length > 0 && (
                      <div className="char-extensions-box">
                        <span className="char-spec-label mono">EXTENSIONS:</span>
                        <pre className="sheet-quote mono dark-code">
                          {JSON.stringify(selected.extensions, null, 2)}
                        </pre>
                      </div>
                    )}
                  </section>
                </div>
              )}

              <footer className="sheet-foot mono">
                {t('characters.appFoot')}
              </footer>
            </div>
          </article>
        </div>
      )}

      {/* 角色卡编辑 / 上传可视化弹层 */}
      {editorTarget && (
        <CharacterEditorModal
          isOpen={!!editorTarget}
          character={editorTarget}
          currentUser={user}
          onClose={() => setEditorTarget(null)}
          onSaved={handleEditorSaved}
          onDeleted={() => {
            setEditorTarget(null);
            setSelected(null);
            load();
          }}
        />
      )}
    </div>
  );
}
