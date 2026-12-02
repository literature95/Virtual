import React, { useState, useEffect, useId, useMemo, useRef } from 'react';
import { useI18n } from '../i18n';
import { useConfirm } from './ConfirmDialog';
import { api } from '../api/client';
import {
  normalizeCharacter,
  formatExampleMessages,
  parseExampleMessages,
} from '../lib/character';
import { extractCharaFromPng, stripDataAvatar } from '../lib/charaCard';

/**
 * 触发关键词可视化编辑器组件
 */
function EntryKeywordsEditor({ keys = [], onChange }) {
  const [inputVal, setInputVal] = useState('');

  const addKeys = (raw) => {
    if (!raw) return;
    const parts = raw
      .split(/[,，\n\t]+/)
      .map((s) => s.trim())
      .filter(Boolean);
    if (parts.length === 0) return;
    const next = [...keys];
    for (const p of parts) {
      if (!next.includes(p)) next.push(p);
    }
    onChange(next);
    setInputVal('');
  };

  const removeKey = (idx) => {
    onChange(keys.filter((_, i) => i !== idx));
  };

  return (
    <div className="editor-entry-keywords-wrap">
      <div className="editor-entry-keywords-list">
        {keys.map((k, idx) => (
          <span key={idx} className="char-book-key-pill mono editable">
            {k}
            <button
              type="button"
              className="key-pill-del"
              onClick={() => removeKey(idx)}
              title="删除此关键词"
            >
              ×
            </button>
          </span>
        ))}
        {keys.length === 0 && (
          <span className="editor-keys-empty-tip mono">
            暂无触发关键词（若未勾选常驻激活，此条目将不会在对话中触发）
          </span>
        )}
      </div>
      <div className="editor-entry-keyword-input-row">
        <input
          type="text"
          className="auth-input mono"
          value={inputVal}
          onChange={(e) => setInputVal(e.target.value)}
          onKeyDown={(e) => {
            if (e.key === 'Enter' || e.key === ',') {
              e.preventDefault();
              addKeys(inputVal);
            }
          }}
          onBlur={() => {
            if (inputVal.trim()) addKeys(inputVal);
          }}
          placeholder="+ 输入触发关键词（支持逗号或回车快速添加，亦可直接粘贴逗号分隔词）…"
        />
        <button
          type="button"
          className="btn-ghost-sm"
          onClick={() => addKeys(inputVal)}
          disabled={!inputVal.trim()}
        >
          添加词条
        </button>
      </div>
    </div>
  );
}

/**
 * 自动计算递增版本号（例如 1.0 -> 1.1，1.9 -> 1.10，2.0.0 -> 2.0.1）
 */
function getNextVersion(currentVersion) {
  const v = String(currentVersion || '1.0').trim().replace(/^[vV]/, '');
  if (!v) return '1.1';
  const parts = v.split('.');
  if (parts.length === 1) {
    const num = parseInt(parts[0], 10);
    return !isNaN(num) ? `${num}.1` : `${v}.1`;
  }
  const lastNum = parseInt(parts[parts.length - 1], 10);
  if (!isNaN(lastNum)) {
    parts[parts.length - 1] = String(lastNum + 1);
    return parts.join('.');
  }
  return `${v}.1`;
}

export default function CharacterEditorModal({
  isOpen,
  character,
  initialFile,
  currentUser,
  onClose,
  onSaved,
  onDeleted,
}) {
  const { t } = useI18n();
  const confirm = useConfirm();
  const modalTitleId = useId();

  const isNew = !character?.id;
  const authorId = character?.author_user_id || character?.authorUserId || character?.user_id;
  const isAuthor =
    isNew ||
    !authorId ||
    !currentUser?.id ||
    String(authorId).toLowerCase() === String(currentUser.id).toLowerCase();

  const [activeTab, setActiveTab] = useState('basic'); // basic | persona | dialogue | advanced
  const [busy, setBusy] = useState(false);
  const [errorMsg, setErrorMsg] = useState('');
  const [successNotice, setSuccessNotice] = useState('');
  const [isDragging, setIsDragging] = useState(false);
  const [tagInput, setTagInput] = useState('');

  // 基础与人设状态
  const [name, setName] = useState('');
  const [nickname, setNickname] = useState('');
  const [avatarUrl, setAvatarUrl] = useState('');
  const [avatarFile, setAvatarFile] = useState(null);
  const [avatarPreview, setAvatarPreview] = useState('');
  const [isAvatarFromPngCard, setIsAvatarFromPngCard] = useState(false);
  const [tags, setTags] = useState([]);
  const [creator, setCreator] = useState('');
  const [source, setSource] = useState('');

  const [description, setDescription] = useState('');
  const [personality, setPersonality] = useState('');
  const [scenario, setScenario] = useState('');
  const [thoughtPattern, setThoughtPattern] = useState('');
  const [creatorNotes, setCreatorNotes] = useState('');

  // 对话状态
  const [firstMes, setFirstMes] = useState('');
  const [alternateGreetings, setAlternateGreetings] = useState([]);
  const [groupOnlyGreetings, setGroupOnlyGreetings] = useState([]);
  const [exampleMessages, setExampleMessages] = useState([]);

  // 高级状态
  const [systemPrompt, setSystemPrompt] = useState('');
  const [postHistoryInstructions, setPostHistoryInstructions] = useState('');
  const [characterVersion, setCharacterVersion] = useState('1.0');
  const [characterBook, setCharacterBook] = useState(null);
  const [bookSearch, setBookSearch] = useState('');
  const [bookExpandedEntries, setBookExpandedEntries] = useState({});
  const [bookShowAdvancedConfig, setBookShowAdvancedConfig] = useState(false);
  const bookFileInputRef = useRef(null);
  const [extensions, setExtensions] = useState({});
  const [creatorNotesMultilingual, setCreatorNotesMultilingual] = useState({});

  // 保存与版本控制模式
  const [saveMode, setSaveMode] = useState('new_version'); // 'new_version' (默认) | 'overwrite'
  const [customVersion, setCustomVersion] = useState('');
  const [, setIsPublished] = useState(true);

  // 应用卡片数据到表单状态
  const applyCardData = (rawCard, file = null) => {
    const c = normalizeCharacter(rawCard);

    setName(c.name || '');
    setNickname(c.nickname || '');

    if (file) {
      setAvatarFile(file);
      setAvatarPreview(URL.createObjectURL(file));
      setAvatarUrl('');
      setIsAvatarFromPngCard(true);
    } else if (c.avatarUrl || c.avatar_url) {
      setAvatarUrl(c.avatarUrl || c.avatar_url);
      setAvatarPreview(c.avatarUrl || c.avatar_url);
      setAvatarFile(null);
      setIsAvatarFromPngCard(false);
    } else {
      setAvatarFile(null);
      setAvatarPreview('');
      setAvatarUrl('');
      setIsAvatarFromPngCard(false);
    }

    setTags(Array.isArray(c.tags) ? [...c.tags] : []);
    setCreator(c.creator || currentUser?.nickname || '');
    setSource(Array.isArray(c.source) ? c.source.join(', ') : String(c.source || ''));

    setDescription(c.description || '');
    setPersonality(c.personality || '');
    setScenario(c.scenario || '');
    setThoughtPattern(c.thought_pattern || c.thoughtPattern || '');
    setCreatorNotes(c.creatorNotes || c.creator_notes || '');

    setFirstMes(c.first_mes || c.firstMessage || '');
    setAlternateGreetings(
      Array.isArray(c.alternateGreetings || c.alternate_greetings)
        ? [...(c.alternateGreetings || c.alternate_greetings)]
        : []
    );
    setGroupOnlyGreetings(
      Array.isArray(c.group_only_greetings) ? [...c.group_only_greetings] : []
    );
    setExampleMessages(
      Array.isArray(c.exampleMessages || c.example_messages) && (c.exampleMessages || c.example_messages).length > 0
        ? [...(c.exampleMessages || c.example_messages)]
        : parseExampleMessages(c.mes_example || '')
    );

    setSystemPrompt(c.systemPrompt || c.system_prompt || '');
    setPostHistoryInstructions(
      c.postHistoryInstructions || c.post_history_instructions || ''
    );
    const ver = String(c.characterVersion || c.character_version || '1.0');
    setCharacterVersion(ver);
    setCustomVersion(getNextVersion(ver));

    const b = c.characterBook || c.character_book || null;
    setCharacterBook(b);
    setBookSearch('');
    if (b) {
      const bEntries = Array.isArray(b.entries)
        ? b.entries
        : b.entries && typeof b.entries === 'object'
          ? Object.values(b.entries)
          : [];
      const initExp = {};
      bEntries.slice(0, 3).forEach((_, idx) => {
        initExp[idx] = true;
      });
      setBookExpandedEntries(initExp);
    } else {
      setBookExpandedEntries({});
    }

    setExtensions(c.extensions || {});
    setCreatorNotesMultilingual(c.creatorNotesMultilingual || c.creator_notes_multilingual || {});

    setIsPublished(c.published !== false);
  };

  // 处理 PNG / JSON 角色卡文件解析导入
  const handleFileImport = async (file) => {
    if (!file) return;
    setBusy(true);
    setErrorMsg('');
    setSuccessNotice('');
    try {
      let obj;
      if (file.type === 'image/png' || /\.png$/i.test(file.name)) {
        obj = await extractCharaFromPng(file);
        applyCardData(obj, file);
        setSuccessNotice(
          `✓ 已成功读取 PNG 角色卡「${file.name}」！已自动将 PNG 图片设为立绘，并提取全部 JSON 人设字段，您可以在下方各标签中自由查看和编辑。`
        );
      } else {
        const text = await file.text();
        obj = JSON.parse(text.replace(/^\uFEFF/, ''));
        obj = stripDataAvatar(obj);
        applyCardData(obj, null);
        setSuccessNotice(
          `✓ 已成功读取 JSON 角色卡「${file.name}」！已提取全部人设字段，您可以在下方各标签中自由查看和编辑。`
        );
      }
    } catch (err) {
      setErrorMsg(`角色卡文件解析失败: ${err.message || err}`);
    } finally {
      setBusy(false);
    }
  };

  // 初始化卡片数据
  useEffect(() => {
    if (!isOpen) return;
    setErrorMsg('');
    setSuccessNotice('');
    setActiveTab('basic');
    setSaveMode('new_version');

    if (initialFile) {
      handleFileImport(initialFile);
    } else if (character && character.id) {
      applyCardData(character);
      // 权威全量字段拉取（补全 scenario、character_book、extensions 等）
      api
        .character(character.id)
        .then((fullCard) => {
          if (fullCard && typeof fullCard === 'object') {
            applyCardData(fullCard);
          }
        })
        .catch(() => {});
    } else if (character && Object.keys(character).length > 0) {
      applyCardData(character);
    } else {
      applyCardData({
        creator: currentUser?.nickname || '',
        character_version: '1.0',
        published: true,
      });
    }
  }, [isOpen, character, initialFile, currentUser]); // eslint-disable-line react-hooks/exhaustive-deps

  // 弹窗打开时锁定背景滚动并支持 ESC 键快捷关闭
  useEffect(() => {
    if (!isOpen) return;
    const prevOverflow = document.body.style.overflow;
    document.body.style.overflow = 'hidden';
    const handleKeyDown = (e) => {
      if (e.key === 'Escape') {
        onClose();
      }
    };
    window.addEventListener('keydown', handleKeyDown);
    return () => {
      document.body.style.overflow = prevOverflow;
      window.removeEventListener('keydown', handleKeyDown);
    };
  }, [isOpen, onClose]);

  if (!isOpen) return null;

  // 处理立绘图片选择
  const handleAvatarFileChange = (e) => {
    const file = e.target.files?.[0];
    if (!file) return;
    setAvatarFile(file);
    const preview = URL.createObjectURL(file);
    setAvatarPreview(preview);
    setIsAvatarFromPngCard(false);
  };

  // 处理标签增删
  const handleAddTag = () => {
    const trimmed = tagInput.trim();
    if (trimmed && !tags.includes(trimmed)) {
      setTags([...tags, trimmed]);
      setTagInput('');
    }
  };

  const handleRemoveTag = (idx) => {
    setTags(tags.filter((_, i) => i !== idx));
  };

  // 处理备用问候增删改
  const handleAddAlternateGreeting = () => {
    setAlternateGreetings([...alternateGreetings, '']);
  };

  const handleUpdateAlternateGreeting = (idx, val) => {
    const updated = [...alternateGreetings];
    updated[idx] = val;
    setAlternateGreetings(updated);
  };

  const handleRemoveAlternateGreeting = (idx) => {
    setAlternateGreetings(alternateGreetings.filter((_, i) => i !== idx));
  };

  // 处理群聊专属问候增删改
  const handleAddGroupGreeting = () => {
    setGroupOnlyGreetings([...groupOnlyGreetings, '']);
  };

  const handleUpdateGroupGreeting = (idx, val) => {
    const updated = [...groupOnlyGreetings];
    updated[idx] = val;
    setGroupOnlyGreetings(updated);
  };

  const handleRemoveGroupGreeting = (idx) => {
    setGroupOnlyGreetings(groupOnlyGreetings.filter((_, i) => i !== idx));
  };

  // 处理示例对话增删改（成对对话）
  const handleAddExamplePair = () => {
    setExampleMessages([
      ...exampleMessages,
      { role: 'user', name: '{{user}}', message: '' },
      { role: 'char', name: '{{char}}', message: '' },
    ]);
  };

  const handleUpdateExampleMessage = (idx, val) => {
    const updated = [...exampleMessages];
    updated[idx] = { ...updated[idx], message: val };
    setExampleMessages(updated);
  };

  const handleRemoveExamplePair = (pairIndex) => {
    const startIdx = pairIndex * 2;
    setExampleMessages(
      exampleMessages.filter((_, i) => i !== startIdx && i !== startIdx + 1)
    );
  };

  // 规范化与计算世界书条目列表
  const bookEntries = useMemo(() => {
    if (!characterBook) return [];
    if (Array.isArray(characterBook.entries)) return characterBook.entries;
    if (characterBook.entries && typeof characterBook.entries === 'object') {
      return Object.values(characterBook.entries);
    }
    return [];
  }, [characterBook]);

  // 世界书搜索过滤
  const filteredBookEntries = useMemo(() => {
    if (!bookSearch.trim()) {
      return bookEntries.map((entry, index) => ({ entry, originalIndex: index }));
    }
    const q = bookSearch.trim().toLowerCase();
    return bookEntries
      .map((entry, index) => ({ entry, originalIndex: index }))
      .filter(({ entry, originalIndex }) => {
        const comment = String(entry.comment || entry.name || '').toLowerCase();
        const content = String(entry.content || '').toLowerCase();
        const keys = Array.isArray(entry.keys) ? entry.keys.join(' ').toLowerCase() : '';
        const orderStr = String(entry.insertion_order ?? originalIndex);
        return (
          comment.includes(q) ||
          content.includes(q) ||
          keys.includes(q) ||
          orderStr.includes(q)
        );
      });
  }, [bookEntries, bookSearch]);

  // 创建新世界书
  const handleCreateBook = () => {
    const defaultBook = {
      name: name ? `${name}的世界书` : '未命名世界书',
      description: '',
      scan_depth: 100,
      token_budget: 500,
      recursive_scanning: false,
      entries: [
        {
          id: Date.now(),
          keys: ['示例关键词'],
          comment: '世界观设定 1',
          content: '【世界观设定】在此输入当玩家提到关键词时注入给 AI 的背景设定。',
          enabled: true,
          constant: false,
          insertion_order: 100,
          position: 'before_char',
        },
      ],
    };
    setCharacterBook(defaultBook);
    setBookExpandedEntries({ 0: true });
    setSuccessNotice('✓ 已创建新世界书，您可以自由添加、搜索与配置设定条目。');
  };

  // 更新世界书元数据（名称、描述、引擎配置）
  const handleUpdateBookMeta = (field, value) => {
    setCharacterBook((prev) => ({
      ...(prev || { entries: [] }),
      [field]: value,
    }));
  };

  // 添加新世界书条目
  const handleAddBookEntry = () => {
    const curEntries = Array.isArray(characterBook?.entries) ? characterBook.entries : [];
    const newIdx = curEntries.length;
    const newEntry = {
      id: Date.now(),
      keys: [],
      comment: `新设定条目 #${newIdx + 1}`,
      content: '',
      enabled: true,
      constant: false,
      insertion_order: 100,
      position: 'before_char',
    };
    const updated = [...curEntries, newEntry];
    setCharacterBook((prev) => ({
      ...(prev || { name: `${name || '角色'}的世界书` }),
      entries: updated,
    }));
    setBookExpandedEntries((prev) => ({
      ...prev,
      [newIdx]: true,
    }));
  };

  // 更新指定条目
  const handleUpdateBookEntry = (originalIndex, patch) => {
    const curEntries = Array.isArray(characterBook?.entries) ? characterBook.entries : [];
    const updated = [...curEntries];
    updated[originalIndex] = { ...updated[originalIndex], ...patch };
    setCharacterBook((prev) => ({
      ...(prev || {}),
      entries: updated,
    }));
  };

  // 删除指定条目
  const handleDeleteBookEntry = async (originalIndex) => {
    const curEntries = Array.isArray(characterBook?.entries) ? characterBook.entries : [];
    const target = curEntries[originalIndex];
    const itemTitle = target?.comment || target?.name || `条目 #${originalIndex + 1}`;
    const ok = await confirm({
      title: '删除设定条目',
      message: `确定要删除条目「${itemTitle}」吗？`,
      confirmText: '确认删除',
      danger: true,
    });
    if (!ok) return;
    const updated = curEntries.filter((_, idx) => idx !== originalIndex);
    setCharacterBook((prev) => ({
      ...(prev || {}),
      entries: updated,
    }));
  };

  // 复制克隆指定条目
  const handleDuplicateBookEntry = (originalIndex) => {
    const curEntries = Array.isArray(characterBook?.entries) ? characterBook.entries : [];
    const target = curEntries[originalIndex];
    if (!target) return;
    const cloned = {
      ...target,
      id: Date.now(),
      comment: `${target.comment || target.name || '条目'} (副本)`,
      keys: Array.isArray(target.keys) ? [...target.keys] : [],
    };
    const updated = [...curEntries];
    updated.splice(originalIndex + 1, 0, cloned);
    setCharacterBook((prev) => ({
      ...(prev || {}),
      entries: updated,
    }));
    setBookExpandedEntries((prev) => ({
      ...prev,
      [originalIndex + 1]: true,
    }));
  };

  // 上下移动条目排序
  const handleMoveBookEntry = (originalIndex, direction) => {
    const curEntries = Array.isArray(characterBook?.entries) ? characterBook.entries : [];
    const targetIdx = originalIndex + direction;
    if (targetIdx < 0 || targetIdx >= curEntries.length) return;
    const updated = [...curEntries];
    const [moved] = updated.splice(originalIndex, 1);
    updated.splice(targetIdx, 0, moved);
    setCharacterBook((prev) => ({
      ...(prev || {}),
      entries: updated,
    }));
    setBookExpandedEntries((prev) => {
      const next = { ...prev };
      const curExp = prev[originalIndex];
      const targetExp = prev[targetIdx];
      next[targetIdx] = curExp;
      next[originalIndex] = targetExp;
      return next;
    });
  };

  // 全部展开 / 收起
  const handleToggleExpandAll = (expand) => {
    const next = {};
    if (expand) {
      bookEntries.forEach((_, idx) => {
        next[idx] = true;
      });
    }
    setBookExpandedEntries(next);
  };

  // 导入外部世界书 JSON
  const handleImportBookFile = async (file) => {
    if (!file) return;
    setBusy(true);
    setErrorMsg('');
    setSuccessNotice('');
    try {
      const text = await file.text();
      const json = JSON.parse(text.replace(/^\uFEFF/, ''));
      const bookCandidate =
        json.data?.character_book ||
        json.character_book ||
        json.characterBook ||
        json;

      let rawEntries = bookCandidate.entries;
      if (!rawEntries && (bookCandidate.items || bookCandidate.lorebook_entries)) {
        rawEntries = bookCandidate.items || bookCandidate.lorebook_entries;
      }
      let normalizedEntries = [];
      if (Array.isArray(rawEntries)) {
        normalizedEntries = rawEntries;
      } else if (rawEntries && typeof rawEntries === 'object') {
        normalizedEntries = Object.values(rawEntries);
      }

      const importedBook = {
        name: bookCandidate.name || file.name.replace(/\.[^/.]+$/, ''),
        description: bookCandidate.description || '',
        scan_depth: bookCandidate.scan_depth ?? 100,
        token_budget: bookCandidate.token_budget ?? 500,
        recursive_scanning: !!bookCandidate.recursive_scanning,
        entries: normalizedEntries.map((e, idx) => ({
          id: e.id ?? Date.now() + idx,
          keys: Array.isArray(e.keys)
            ? e.keys.filter(Boolean)
            : typeof e.keys === 'string'
              ? e.keys.split(/[,，\n]/).map((s) => s.trim()).filter(Boolean)
              : [],
          comment: e.comment || e.name || `条目 #${idx + 1}`,
          content: e.content || '',
          enabled: e.enabled !== false,
          constant: !!e.constant,
          insertion_order: e.insertion_order ?? e.order ?? 100,
          position: e.position || 'before_char',
        })),
      };

      setCharacterBook(importedBook);
      const initExp = {};
      importedBook.entries.slice(0, 3).forEach((_, idx) => {
        initExp[idx] = true;
      });
      setBookExpandedEntries(initExp);
      setSuccessNotice(
        `✓ 已成功导入世界书「${importedBook.name}」（共 ${importedBook.entries.length} 个条目）！`
      );
    } catch (err) {
      setErrorMsg(`世界书文件解析失败: ${err.message || err}`);
    } finally {
      setBusy(false);
    }
  };

  // 导出世界书 JSON
  const handleExportBook = () => {
    if (!characterBook) return;
    const exportData = {
      name: characterBook.name || name || 'World Book',
      description: characterBook.description || '',
      scan_depth: characterBook.scan_depth ?? 100,
      token_budget: characterBook.token_budget ?? 500,
      recursive_scanning: !!characterBook.recursive_scanning,
      entries: bookEntries,
    };
    const blob = new Blob([JSON.stringify(exportData, null, 2)], {
      type: 'application/json;charset=utf-8',
    });
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    const safeName = (exportData.name || 'worldbook').replace(
      /[^\w\u4e00-\u9fa5\-_]/g,
      '_'
    );
    a.download = `${safeName}.json`;
    document.body.appendChild(a);
    a.click();
    document.body.removeChild(a);
    URL.revokeObjectURL(url);
  };

  // 清空/解绑世界书
  const handleClearBook = async () => {
    const ok = await confirm({
      title: '解绑世界书',
      message: `确定要解绑并清空该角色卡的世界书吗？\n当前内嵌的 ${bookEntries.length} 个设定条目将被移除。建议先点击「📤 导出 JSON」进行备份。`,
      confirmText: '确认解绑清空',
      danger: true,
    });
    if (!ok) return;
    setCharacterBook(null);
    setBookExpandedEntries({});
    setSuccessNotice('✓ 已解绑世界书');
  };

  // 提交保存
  const handleSave = async (publishedState) => {
    if (!isAuthor) {
      setErrorMsg('只有角色卡的原作者可编辑该角色卡');
      return;
    }
    const cleanName = name.trim();
    if (!cleanName) {
      setErrorMsg('角色卡名称不能为空');
      setActiveTab('basic');
      return;
    }

    setBusy(true);
    setErrorMsg('');

    try {
      const targetVersion = isNew
        ? (customVersion.trim() || characterVersion || '1.0')
        : saveMode === 'overwrite'
          ? characterVersion
          : (customVersion.trim() || getNextVersion(characterVersion));

      // 组装标准 CCv2 / CCv3 数据
      const cardData = {
        name: cleanName,
        nickname: nickname.trim() || null,
        description: description.trim() || null,
        personality: personality.trim() || null,
        scenario: scenario.trim() || null,
        first_mes: firstMes.trim() || null,
        first_message: firstMes.trim() || null,
        mes_example: formatExampleMessages(exampleMessages),
        example_messages: exampleMessages,
        system_prompt: systemPrompt.trim() || null,
        post_history_instructions: postHistoryInstructions.trim() || null,
        creator_notes: creatorNotes.trim() || null,
        thought_pattern: thoughtPattern.trim() || null,
        creator: creator.trim() || null,
        character_version: targetVersion,
        tags: tags,
        alternate_greetings: alternateGreetings.filter((g) => g.trim().length > 0),
        group_only_greetings: groupOnlyGreetings.filter((g) => g.trim().length > 0),
        character_book: characterBook
          ? {
              ...characterBook,
              entries: bookEntries,
            }
          : null,
        extensions: extensions,
        creator_notes_multilingual: creatorNotesMultilingual,
        source: source.trim() || 'Character Card Editor',
        avatar: avatarUrl.trim() || null,
      };

      let result;
      if (!isNew && character?.id) {
        // 编辑已有角色卡
        if (avatarFile) {
          const formData = new FormData();
          formData.append('card', JSON.stringify({ spec: 'chara_card_v2', spec_version: '2.0', data: cardData }));
          formData.append('avatar', avatarFile);
          formData.append('character_version', targetVersion);
          formData.append('save_mode', saveMode);
          formData.append('published', publishedState ? '1' : '0');
          result = await api.updateCharacter(character.id, formData);
        } else {
          const payload = {
            save_mode: saveMode,
            character_version: targetVersion,
            published: publishedState,
            avatar_url: avatarUrl.trim() || null,
            data: cardData,
          };
          result = await api.updateCharacter(character.id, payload);
        }
        // 若将原本已发布的角色卡保存为草稿（publishedState === false），
        // 同步将该卡全部版本下架为非公开草稿，防止历史版本留在社区广场
        if (!publishedState && character.published !== false) {
          try {
            await api.setCharacterPublished(character.id, false);
          } catch (_) {}
        }
      } else {
        // 上传 / 创建新角色卡
        const formData = new FormData();
        formData.append('card', JSON.stringify({ spec: 'chara_card_v2', spec_version: '2.0', data: cardData }));
        if (avatarFile) {
          formData.append('avatar', avatarFile);
        }
        formData.append('character_version', targetVersion || '1.0');
        formData.append('published', publishedState ? '1' : '0');
        result = await api.uploadCharacter(formData);
      }

      if (onSaved) {
        onSaved({
          ...(character || {}),
          ...cardData,
          id: result?.id || character?.id,
          characterVersion: targetVersion,
          character_version: targetVersion,
          published: publishedState,
          avatarUrl: result?.avatarUrl || avatarPreview || character?.avatarUrl,
          avatar_url: result?.avatarUrl || avatarPreview || character?.avatar_url,
        });
      }
      onClose();
    } catch (err) {
      setErrorMsg(err.message || '保存角色卡失败，请重试');
    } finally {
      setBusy(false);
    }
  };

  // 一键下架角色卡（仅发布者本人）
  const handleUnpublish = async () => {
    if (!isAuthor || !character?.id) return;
    const ok = await confirm({
      title: '下架角色卡',
      message: `确定要下架角色卡「${name || character.name || '该卡片'}」吗？\n下架后将转为私有草稿移入草稿箱，社区广场中将不再公开展示，您可以随时重新编辑或重新发布。`,
      confirmText: '确认下架',
      danger: true,
    });
    if (!ok) return;
    setBusy(true);
    setErrorMsg('');
    try {
      await api.setCharacterPublished(character.id, false);
      if (onSaved) {
        onSaved({
          ...(character || {}),
          published: false,
        });
      }
      onClose();
    } catch (err) {
      setErrorMsg(err.message || '下架失败，请重试');
    } finally {
      setBusy(false);
    }
  };

  // 彻底删除角色卡或草稿（仅发布者本人）
  const handleDelete = async () => {
    if (!isAuthor || !character?.id) return;
    const isDraft = character?.published === false;
    const cardTitle = name || character.name || '该卡片';
    const ok = await confirm({
      title: isDraft ? '删除草稿' : '删除角色卡',
      message: isDraft
        ? `确定要彻底删除草稿「${cardTitle}」吗？\n删除后不可恢复。`
        : `确定要彻底删除角色卡「${cardTitle}」吗？\n删除后该卡所有版本及社区展示均将被永久清除。`,
      confirmText: '确认删除',
      danger: true,
    });
    if (!ok) return;
    setBusy(true);
    setErrorMsg('');
    try {
      await api.deleteCharacter(character.id);
      if (onDeleted) {
        onDeleted(character);
      } else if (onSaved) {
        onSaved(null);
      }
      onClose();
    } catch (err) {
      setErrorMsg(err.message || '删除失败，请重试');
    } finally {
      setBusy(false);
    }
  };

  return (
    <div
      className="veil char-editor-overlay"
      role="dialog"
      aria-modal="true"
      aria-labelledby={modalTitleId}
      onClick={onClose}
    >
      <div
        className="sheet auth-sheet char-editor-modal"
        onClick={(e) => e.stopPropagation()}
      >
        {/* 头部标题与版本状态 */}
        <div className="char-editor-header">
          <div className="char-editor-header-info">
            <h2 id={modalTitleId} className="auth-sheet-title">
              {isNew ? '上传 / 创作角色卡' : '编辑角色卡'}
            </h2>
            <p className="auth-sheet-sub">
              {isNew ? (
                <span>支持选择或拖入 PNG 角色卡（自动识别立绘与人设），或手动填写全字段后发布</span>
              ) : (
                <>
                  正在编辑：<strong className="mono">{name || character?.name}</strong>
                  <span className="editor-ver-pill">当前 v{characterVersion}</span>
                  {character?.published === false && (
                    <span className="tile-chip draft" style={{ marginLeft: 6, verticalAlign: 'middle', fontSize: '11px', padding: '1px 7px' }}>草稿</span>
                  )}
                  {!isAuthor && (
                    <span className="editor-no-perm-tag">⚠️ 仅原作者可编辑</span>
                  )}
                </>
              )}
            </p>
          </div>
          <button
            type="button"
            className="editor-close-btn"
            onClick={onClose}
            aria-label={t('common.close')}
          >
            ×
          </button>
        </div>

        {/* 角色卡文件导入拖放区 */}
        <div
          className={`editor-dropzone ${isDragging ? 'dragging' : ''}`}
          onDragOver={(e) => {
            e.preventDefault();
            setIsDragging(true);
          }}
          onDragLeave={() => setIsDragging(false)}
          onDrop={(e) => {
            e.preventDefault();
            setIsDragging(false);
            const f = e.dataTransfer.files?.[0];
            if (f) handleFileImport(f);
          }}
        >
          <div className="editor-dropzone-content">
            <span className="editor-dropzone-icon" aria-hidden="true">📥</span>
            <div className="editor-dropzone-text">
              <span className="dropzone-title">
                {isNew
                  ? '点击选择或拖入 PNG 角色卡 / JSON 文件'
                  : '从外部 PNG 角色卡或 JSON 文件导入/替换字段'}
              </span>
              <span className="dropzone-sub">
                自动将 PNG 图片设为立绘并提取全部人设，按可视化编辑格式显示供您自由修改
              </span>
            </div>
            <label className="dropzone-pick-btn">
              选择文件
              <input
                type="file"
                accept=".png,image/png,.json,application/json"
                style={{ display: 'none' }}
                onChange={(e) => {
                  const f = e.target.files?.[0];
                  if (f) handleFileImport(f);
                  e.target.value = '';
                }}
              />
            </label>
          </div>
        </div>

        {/* 成功解析提示 */}
        {successNotice && (
          <div className="upload-msg ok" style={{ margin: '0 26px 12px' }}>
            {successNotice}
          </div>
        )}

        {/* 错误提示横幅 */}
        {errorMsg && (
          <div className="upload-msg err" style={{ margin: '0 26px 12px' }}>
            {errorMsg}
          </div>
        )}

        {/* 选项卡导航 */}
        <div className="char-editor-tabs">
          <button
            type="button"
            className={`char-editor-tab-btn ${activeTab === 'basic' ? 'active' : ''}`}
            onClick={() => setActiveTab('basic')}
          >
            📋 基本信息
          </button>
          <button
            type="button"
            className={`char-editor-tab-btn ${activeTab === 'persona' ? 'active' : ''}`}
            onClick={() => setActiveTab('persona')}
          >
            🎭 人设背景
          </button>
          <button
            type="button"
            className={`char-editor-tab-btn ${activeTab === 'dialogue' ? 'active' : ''}`}
            onClick={() => setActiveTab('dialogue')}
          >
            💬 开场与对白
          </button>
          <button
            type="button"
            className={`char-editor-tab-btn ${activeTab === 'book' ? 'active' : ''}`}
            onClick={() => setActiveTab('book')}
          >
            📚 世界书
            {bookEntries.length > 0 && (
              <span className="editor-tab-badge mono">{bookEntries.length}</span>
            )}
          </button>
          <button
            type="button"
            className={`char-editor-tab-btn ${activeTab === 'advanced' ? 'active' : ''}`}
            onClick={() => setActiveTab('advanced')}
          >
            ⚙️ 高级设置
          </button>
        </div>

        {/* 选项卡内容 */}
        <div className="char-editor-body">
          {/* TAB 1: 基本信息 */}
          {activeTab === 'basic' && (
            <div className="editor-tab-pane">
              <div className="editor-field-row">
                <div className="editor-field" style={{ flex: 2 }}>
                  <label className="upload-label">
                    角色名称 <span className="req-star">*</span>
                  </label>
                  <input
                    type="text"
                    className="auth-input"
                    value={name}
                    onChange={(e) => setName(e.target.value)}
                    placeholder="输入角色全名…"
                  />
                </div>
                <div className="editor-field" style={{ flex: 1.2 }}>
                  <label className="upload-label">常用昵称 / 简称</label>
                  <input
                    type="text"
                    className="auth-input"
                    value={nickname}
                    onChange={(e) => setNickname(e.target.value)}
                    placeholder="如：希露、小妲…"
                  />
                </div>
              </div>

              {/* 立绘与头像 */}
              <div className="editor-field">
                <label className="upload-label">立绘头像</label>
                <div className="editor-avatar-box">
                  <div className="editor-avatar-preview">
                    {avatarPreview ? (
                      <img src={avatarPreview} alt={name} />
                    ) : (
                      <div className="editor-avatar-placeholder">
                        {name ? name.charAt(0) : '?'}
                      </div>
                    )}
                  </div>
                  <div className="editor-avatar-inputs">
                    <div className="editor-file-picker">
                      <label className="btn-ghost editor-file-btn">
                        选择/更换立绘图片…
                        <input
                          type="file"
                          accept="image/jpeg,image/png,image/webp,image/gif"
                          style={{ display: 'none' }}
                          onChange={handleAvatarFileChange}
                        />
                      </label>
                      {avatarFile && (
                        <div style={{ display: 'inline-flex', alignItems: 'center', gap: 6 }}>
                          <span className="editor-file-name mono">
                            已选: {avatarFile.name} ({(avatarFile.size / 1024).toFixed(0)}KB)
                          </span>
                          <button
                            type="button"
                            className="editor-avatar-clear-btn"
                            onClick={() => {
                              setAvatarFile(null);
                              setAvatarPreview(avatarUrl || '');
                              setIsAvatarFromPngCard(false);
                            }}
                            title="清除已选文件"
                          >
                            清除
                          </button>
                        </div>
                      )}
                    </div>
                    {isAvatarFromPngCard && avatarFile && (
                      <div className="editor-avatar-auto-tag">
                        ✨ 已自动将上传的 PNG 图片设为角色立绘
                      </div>
                    )}
                    <div className="editor-subfield" style={{ marginTop: 8 }}>
                      <input
                        type="text"
                        className="auth-input mono"
                        value={avatarUrl}
                        onChange={(e) => {
                          setAvatarUrl(e.target.value);
                          if (!avatarFile) setAvatarPreview(e.target.value);
                        }}
                        placeholder="或填入头像图片 URL（如 /uploads/... 或 https://...）"
                      />
                    </div>
                  </div>
                </div>
              </div>

              {/* 标签管理 */}
              <div className="editor-field">
                <label className="upload-label">角色标签</label>
                <div className="editor-tags-wrap">
                  {tags.map((t, idx) => (
                    <span key={idx} className="editor-tag-pill">
                      #{t}
                      <button
                        type="button"
                        className="editor-tag-del"
                        onClick={() => handleRemoveTag(idx)}
                      >
                        ×
                      </button>
                    </span>
                  ))}
                  <div className="editor-tag-input-box">
                    <input
                      type="text"
                      className="editor-tag-inline-input"
                      value={tagInput}
                      onChange={(e) => setTagInput(e.target.value)}
                      onKeyDown={(e) => {
                        if (e.key === 'Enter') {
                          e.preventDefault();
                          handleAddTag();
                        }
                      }}
                      placeholder="+ 添加标签（按回车）"
                    />
                  </div>
                </div>
              </div>

              <div className="editor-field-row">
                <div className="editor-field" style={{ flex: 1 }}>
                  <label className="upload-label">创作者署名</label>
                  <input
                    type="text"
                    className="auth-input"
                    value={creator}
                    onChange={(e) => setCreator(e.target.value)}
                    placeholder="创作者名称"
                  />
                </div>
                <div className="editor-field" style={{ flex: 1 }}>
                  <label className="upload-label">卡片来源 / 原作出处</label>
                  <input
                    type="text"
                    className="auth-input"
                    value={source}
                    onChange={(e) => setSource(e.target.value)}
                    placeholder="如：原创、Character Card upload…"
                  />
                </div>
              </div>
            </div>
          )}

          {/* TAB 2: 人设背景 */}
          {activeTab === 'persona' && (
            <div className="editor-tab-pane">
              <div className="editor-field">
                <label className="upload-label">
                  角色简介与外貌描述（Description）
                </label>
                <textarea
                  className="upload-json editor-textarea"
                  rows={4}
                  value={description}
                  onChange={(e) => setDescription(e.target.value)}
                  placeholder="描写角色的外貌特征、身份背景、初次相遇场景等…"
                />
              </div>

              <div className="editor-field">
                <label className="upload-label">
                  性格特征与深度人设（Personality / Persona）
                </label>
                <textarea
                  className="upload-json editor-textarea"
                  rows={4}
                  value={personality}
                  onChange={(e) => setPersonality(e.target.value)}
                  placeholder="角色的核心性格、心理防线、说话口吻、行为偏好…"
                />
              </div>

              <div className="editor-field">
                <label className="upload-label">
                  场景与当前情境（Scenario）
                </label>
                <textarea
                  className="upload-json editor-textarea"
                  rows={3}
                  value={scenario}
                  onChange={(e) => setScenario(e.target.value)}
                  placeholder="当前对话发生的场景与上下文情境…"
                />
              </div>

              <div className="editor-field">
                <label className="upload-label">
                  思考模式 / 认知逻辑（Thought Pattern）
                  <span className="editor-label-tip">CCv3 认知思考协议，定义内心独白、思维链 (&lt;think&gt;) 或推理指令</span>
                </label>
                <textarea
                  className="upload-json editor-textarea"
                  rows={2}
                  value={thoughtPattern}
                  onChange={(e) => setThoughtPattern(e.target.value)}
                  placeholder="如：<think>在回答前深入剖析当事人的动机与情绪状态...</think>"
                />
              </div>

              <div className="editor-field">
                <label className="upload-label">
                  创作者留言 / 玩法建议（Creator Notes）
                </label>
                <textarea
                  className="upload-json editor-textarea"
                  rows={2}
                  value={creatorNotes}
                  onChange={(e) => setCreatorNotes(e.target.value)}
                  placeholder="向使用者说明推荐使用的预设模型、温度值或游玩注意事项…"
                />
              </div>
            </div>
          )}

          {/* TAB 3: 开场与对白 */}
          {activeTab === 'dialogue' && (
            <div className="editor-tab-pane">
              <div className="editor-field">
                <label className="upload-label">
                  主开场白 / 默认问候语（First Message）
                </label>
                <textarea
                  className="upload-json editor-textarea"
                  rows={3}
                  value={firstMes}
                  onChange={(e) => setFirstMes(e.target.value)}
                  placeholder="角色开场发给第一条消息，支持 Markdown…"
                />
              </div>

              {/* 替代问候语 */}
              <div className="editor-field">
                <div className="editor-section-head">
                  <label className="upload-label">
                    备用问候语（Alternate Greetings）
                  </label>
                  <button
                    type="button"
                    className="editor-small-add-btn"
                    onClick={handleAddAlternateGreeting}
                  >
                    + 添加备用问候
                  </button>
                </div>
                {alternateGreetings.length === 0 ? (
                  <div className="editor-empty-hint">暂无备用问候，点击右上角添加。</div>
                ) : (
                  <div className="editor-list-stack">
                    {alternateGreetings.map((alt, idx) => (
                      <div key={idx} className="editor-list-item">
                        <span className="editor-item-badge mono">#{idx + 1}</span>
                        <textarea
                          className="upload-json editor-textarea"
                          rows={2}
                          value={alt}
                          onChange={(e) =>
                            handleUpdateAlternateGreeting(idx, e.target.value)
                          }
                          placeholder={`备用问候语 ${idx + 1}…`}
                        />
                        <button
                          type="button"
                          className="editor-item-del-btn"
                          onClick={() => handleRemoveAlternateGreeting(idx)}
                          title="删除该条问候"
                        >
                          ×
                        </button>
                      </div>
                    ))}
                  </div>
                )}
              </div>

              {/* 群聊专属问候 */}
              <div className="editor-field">
                <div className="editor-section-head">
                  <label className="upload-label">
                    群聊专属问候语（Group Only Greetings）
                  </label>
                  <button
                    type="button"
                    className="editor-small-add-btn"
                    onClick={handleAddGroupGreeting}
                  >
                    + 添加群聊问候
                  </button>
                </div>
                {groupOnlyGreetings.length === 0 ? (
                  <div className="editor-empty-hint">暂无群聊专属问候。</div>
                ) : (
                  <div className="editor-list-stack">
                    {groupOnlyGreetings.map((grp, idx) => (
                      <div key={idx} className="editor-list-item">
                        <span className="editor-item-badge mono">群#{idx + 1}</span>
                        <textarea
                          className="upload-json editor-textarea"
                          rows={2}
                          value={grp}
                          onChange={(e) =>
                            handleUpdateGroupGreeting(idx, e.target.value)
                          }
                          placeholder={`群聊问候语 ${idx + 1}…`}
                        />
                        <button
                          type="button"
                          className="editor-item-del-btn"
                          onClick={() => handleRemoveGroupGreeting(idx)}
                        >
                          ×
                        </button>
                      </div>
                    ))}
                  </div>
                )}
              </div>

              {/* 示例对话 */}
              <div className="editor-field">
                <div className="editor-section-head">
                  <label className="upload-label">
                    示例对话（Example Messages / mes_example）
                  </label>
                  <button
                    type="button"
                    className="editor-small-add-btn"
                    onClick={handleAddExamplePair}
                  >
                    + 添加对白对 (User 问 / Char 答)
                  </button>
                </div>
                {exampleMessages.length === 0 ? (
                  <div className="editor-empty-hint">
                    暂无示例对话。添加示例对话能显著强化 AI 模仿该角色的语气风格。
                  </div>
                ) : (
                  <div className="editor-dialogue-pairs">
                    {Array.from({ length: Math.ceil(exampleMessages.length / 2) }).map(
                      (_, pairIdx) => {
                        const userMsg = exampleMessages[pairIdx * 2];
                        const charMsg = exampleMessages[pairIdx * 2 + 1];
                        return (
                          <div key={pairIdx} className="editor-pair-card">
                            <div className="editor-pair-header">
                              <span className="editor-pair-title mono">
                                对话组 #{pairIdx + 1}
                              </span>
                              <button
                                type="button"
                                className="editor-pair-del"
                                onClick={() => handleRemoveExamplePair(pairIdx)}
                              >
                                删除整组
                              </button>
                            </div>
                            {userMsg && (
                              <div className="editor-bubble-row user">
                                <span className="bubble-label mono">User (用户):</span>
                                <input
                                  type="text"
                                  className="auth-input"
                                  value={userMsg.message}
                                  onChange={(e) =>
                                    handleUpdateExampleMessage(
                                      pairIdx * 2,
                                      e.target.value
                                    )
                                  }
                                  placeholder="用户输入…"
                                />
                              </div>
                            )}
                            {charMsg && (
                              <div className="editor-bubble-row char">
                                <span className="bubble-label mono">
                                  {name || 'Char'} (角色回复):
                                </span>
                                <textarea
                                  className="upload-json editor-textarea"
                                  rows={2}
                                  value={charMsg.message}
                                  onChange={(e) =>
                                    handleUpdateExampleMessage(
                                      pairIdx * 2 + 1,
                                      e.target.value
                                    )
                                  }
                                  placeholder="角色回复内容…"
                                />
                              </div>
                            )}
                          </div>
                        );
                      }
                    )}
                  </div>
                )}
              </div>
            </div>
          )}

          {/* TAB 4: 世界书 (World Book / Lorebook) */}
          {activeTab === 'book' && (
            <div className="editor-tab-pane">
              <input
                type="file"
                ref={bookFileInputRef}
                accept=".json,application/json"
                style={{ display: 'none' }}
                onChange={(e) => {
                  const file = e.target.files?.[0];
                  if (file) handleImportBookFile(file);
                  e.target.value = '';
                }}
              />

              {!characterBook ? (
                /* 空状态引导 */
                <div className="editor-book-empty-wrap">
                  <div className="editor-book-empty-icon">📚</div>
                  <h3 className="editor-book-empty-title">当前角色卡未绑定世界书</h3>
                  <p className="editor-book-empty-desc">
                    世界书（World Book / Lorebook）是 SillyTavern 与角色卡标准生态的核心机制，
                    用于存放世界观设定、背景知识、地理、角色关系等百科词条。<br />
                    当玩家或 AI 在对话中提到设定的关键词时，对应的词条将动态激活并注入提示词。
                  </p>
                  <div className="editor-book-empty-actions">
                    <button
                      type="button"
                      className="auth-btn editor-book-create-btn"
                      onClick={handleCreateBook}
                    >
                      ✨ 创建全新世界书
                    </button>
                    <button
                      type="button"
                      className="btn-ghost editor-book-import-btn"
                      onClick={() => bookFileInputRef.current?.click()}
                    >
                      📥 导入世界书文件 (.json)
                    </button>
                  </div>
                </div>
              ) : (
                /* 世界书详情与可视化编辑 */
                <div className="editor-book-main">
                  {/* 顶部世界书基本信息卡 */}
                  <div className="editor-book-meta-card">
                    <div className="editor-book-meta-top">
                      <div className="editor-book-meta-name-box">
                        <label className="upload-label" style={{ marginBottom: 4 }}>
                          世界书名称
                        </label>
                        <input
                          type="text"
                          className="auth-input font-bold"
                          value={characterBook.name || ''}
                          onChange={(e) => handleUpdateBookMeta('name', e.target.value)}
                          placeholder="例如：艾尔登法环设定集、提瓦特地理百科…"
                        />
                      </div>
                      <div className="editor-book-meta-actions">
                        <button
                          type="button"
                          className="btn-ghost-sm"
                          onClick={() => bookFileInputRef.current?.click()}
                          title="从外部 JSON 文件导入并替换当前世界书"
                        >
                          📥 导入文件
                        </button>
                        <button
                          type="button"
                          className="btn-ghost-sm"
                          onClick={handleExportBook}
                          title="将当前世界书导出为标准 JSON 文件"
                        >
                          📤 导出 JSON
                        </button>
                        <button
                          type="button"
                          className="btn-danger-ghost-sm"
                          onClick={handleClearBook}
                          title="清空并解绑该角色卡的世界书"
                        >
                          🗑️ 解绑清空
                        </button>
                      </div>
                    </div>

                    <div className="editor-book-meta-desc-box">
                      <label className="upload-label" style={{ marginBottom: 4 }}>
                        世界书简述
                      </label>
                      <input
                        type="text"
                        className="auth-input"
                        value={characterBook.description || ''}
                        onChange={(e) => handleUpdateBookMeta('description', e.target.value)}
                        placeholder="简要描述该世界书包含的内容与适用场景…"
                      />
                    </div>

                    {/* 可折叠的引擎底层参数 */}
                    <div className="editor-book-engine-toggle-wrap">
                      <button
                        type="button"
                        className="editor-engine-toggle-btn"
                        onClick={() => setBookShowAdvancedConfig(!bookShowAdvancedConfig)}
                      >
                        <span>⚙️ 触发扫描引擎参数配置</span>
                        <span className="mono">{bookShowAdvancedConfig ? '▲ 收起' : '▼ 展开高级参数'}</span>
                      </button>
                      {bookShowAdvancedConfig && (
                        <div className="editor-book-engine-params">
                          <div className="engine-param-item">
                            <label className="upload-label">扫描深度 (scan_depth)</label>
                            <input
                              type="number"
                              min={1}
                              max={1000}
                              className="auth-input mono"
                              value={characterBook.scan_depth ?? 100}
                              onChange={(e) =>
                                handleUpdateBookMeta('scan_depth', parseInt(e.target.value, 10) || 100)
                              }
                            />
                            <span className="engine-param-tip">向上扫描最近几轮聊天消息寻找触发词</span>
                          </div>
                          <div className="engine-param-item">
                            <label className="upload-label">Token 预算 (token_budget)</label>
                            <input
                              type="number"
                              min={50}
                              max={8000}
                              className="auth-input mono"
                              value={characterBook.token_budget ?? 500}
                              onChange={(e) =>
                                handleUpdateBookMeta('token_budget', parseInt(e.target.value, 10) || 500)
                              }
                            />
                            <span className="engine-param-tip">本世界书注入内容的最大 Token 消耗上限</span>
                          </div>
                          <div className="engine-param-item checkbox">
                            <label className="editor-checkbox-label" style={{ marginTop: 24 }}>
                              <input
                                type="checkbox"
                                checked={!!characterBook.recursive_scanning}
                                onChange={(e) =>
                                  handleUpdateBookMeta('recursive_scanning', e.target.checked)
                                }
                              />
                              <span>递归扫描 (Recursive)</span>
                            </label>
                            <span className="engine-param-tip">激活条目内容包含其他词条关键词时级联触发</span>
                          </div>
                        </div>
                      )}
                    </div>
                  </div>

                  {/* 条目管理工具栏：搜索、计数、展开/折叠、添加 */}
                  <div className="editor-book-toolbar">
                    <div className="editor-book-search-box">
                      <span className="search-icon" aria-hidden="true">🔍</span>
                      <input
                        type="text"
                        className="char-book-search-input"
                        value={bookSearch}
                        onChange={(e) => setBookSearch(e.target.value)}
                        placeholder="搜索条目标题、触发关键词或设定内容…"
                      />
                      {bookSearch && (
                        <button
                          type="button"
                          className="char-book-clear-btn"
                          onClick={() => setBookSearch('')}
                          title="清除搜索"
                        >
                          ✕
                        </button>
                      )}
                    </div>

                    <div className="editor-book-toolbar-right">
                      <span className="editor-book-count-badge mono">
                        {bookSearch
                          ? `匹配 ${filteredBookEntries.length} / ${bookEntries.length} 条`
                          : `共 ${bookEntries.length} 条设定`}
                      </span>
                      <button
                        type="button"
                        className="btn-ghost-sm"
                        onClick={() => handleToggleExpandAll(true)}
                        title="全部展开"
                      >
                        展开全部
                      </button>
                      <button
                        type="button"
                        className="btn-ghost-sm"
                        onClick={() => handleToggleExpandAll(false)}
                        title="全部收起"
                      >
                        收起全部
                      </button>
                      <button
                        type="button"
                        className="auth-btn btn-primary-sm"
                        onClick={handleAddBookEntry}
                      >
                        ➕ 添加新条目
                      </button>
                    </div>
                  </div>

                  {/* 条目手风琴列表 */}
                  <div className="editor-book-entries-list">
                    {filteredBookEntries.length > 0 ? (
                      filteredBookEntries.map(({ entry, originalIndex }) => {
                        const entryId = entry.id ?? originalIndex;
                        const isExpanded = !!bookExpandedEntries[originalIndex];
                        const keys = Array.isArray(entry.keys) ? entry.keys : [];
                        const isFirst = originalIndex === 0;
                        const isLast = originalIndex === bookEntries.length - 1;

                        return (
                          <div
                            key={entryId}
                            className={`editor-entry-item ${entry.enabled === false ? 'disabled' : ''} ${entry.constant ? 'constant' : ''}`}
                          >
                            {/* 条目折叠头部 */}
                            <div
                              className="editor-entry-header"
                              onClick={() =>
                                setBookExpandedEntries((prev) => ({
                                  ...prev,
                                  [originalIndex]: !isExpanded,
                                }))
                              }
                            >
                              <div className="editor-entry-header-left">
                                <span className="editor-entry-arrow mono">
                                  {isExpanded ? '▼' : '▶'}
                                </span>
                                <span className="editor-entry-index mono">
                                  #{originalIndex + 1}
                                </span>
                                <span className="editor-entry-title">
                                  {entry.comment || entry.name || '未命名设定条目'}
                                </span>
                                {entry.constant && (
                                  <span className="editor-constant-pill">⚡ 常驻</span>
                                )}
                                {entry.enabled === false && (
                                  <span className="editor-disabled-pill">🚫 禁用</span>
                                )}
                                {keys.length > 0 ? (
                                  <span className="editor-entry-keys-summary mono">
                                    {keys.length} 关键词: {keys.slice(0, 3).join(', ')}{keys.length > 3 ? '…' : ''}
                                  </span>
                                ) : (
                                  !entry.constant && (
                                    <span className="editor-entry-no-keys-warn">⚠️ 无关键词</span>
                                  )
                                )}
                              </div>

                              <div
                                className="editor-entry-header-tools"
                                onClick={(e) => e.stopPropagation()}
                              >
                                {/* 启用/禁用 开关按钮 */}
                                <button
                                  type="button"
                                  className={`entry-tool-btn toggle ${entry.enabled !== false ? 'active' : ''}`}
                                  onClick={() =>
                                    handleUpdateBookEntry(originalIndex, {
                                      enabled: entry.enabled === false,
                                    })
                                  }
                                  title={entry.enabled !== false ? '已启用（点击禁用）' : '已禁用（点击启用）'}
                                >
                                  {entry.enabled !== false ? '✅ 启用' : '⏸️ 禁用'}
                                </button>

                                {/* 上移 */}
                                <button
                                  type="button"
                                  className="entry-tool-btn"
                                  disabled={isFirst}
                                  onClick={() => handleMoveBookEntry(originalIndex, -1)}
                                  title="上移此条目"
                                >
                                  ↑
                                </button>

                                {/* 下移 */}
                                <button
                                  type="button"
                                  className="entry-tool-btn"
                                  disabled={isLast}
                                  onClick={() => handleMoveBookEntry(originalIndex, 1)}
                                  title="下移此条目"
                                >
                                  ↓
                                </button>

                                {/* 复制 */}
                                <button
                                  type="button"
                                  className="entry-tool-btn"
                                  onClick={() => handleDuplicateBookEntry(originalIndex)}
                                  title="复制克隆此条目"
                                >
                                  📋
                                </button>

                                {/* 删除 */}
                                <button
                                  type="button"
                                  className="entry-tool-btn del"
                                  onClick={() => handleDeleteBookEntry(originalIndex)}
                                  title="删除此条目"
                                >
                                  🗑️
                                </button>
                              </div>
                            </div>

                            {/* 条目展开编辑表单 */}
                            {isExpanded && (
                              <div className="editor-entry-body">
                                {/* 行 1：条目标题、插入权重、插入位置 */}
                                <div className="editor-entry-row">
                                  <div className="editor-entry-field" style={{ flex: 2 }}>
                                    <label className="upload-label">
                                      条目标题 / 备注名 <span className="req-star">*</span>
                                    </label>
                                    <input
                                      type="text"
                                      className="auth-input"
                                      value={entry.comment || entry.name || ''}
                                      onChange={(e) =>
                                        handleUpdateBookEntry(originalIndex, {
                                          comment: e.target.value,
                                        })
                                      }
                                      placeholder="如：王城罗德尔、魔导兵装…"
                                    />
                                  </div>
                                  <div className="editor-entry-field" style={{ flex: 1 }}>
                                    <label className="upload-label">插入权重 (order)</label>
                                    <input
                                      type="number"
                                      className="auth-input mono"
                                      value={entry.insertion_order ?? 100}
                                      onChange={(e) =>
                                        handleUpdateBookEntry(originalIndex, {
                                          insertion_order: parseInt(e.target.value, 10) || 0,
                                        })
                                      }
                                      title="数字越大越先插入上下文"
                                    />
                                  </div>
                                  <div className="editor-entry-field" style={{ flex: 1.4 }}>
                                    <label className="upload-label">插入位置</label>
                                    <select
                                      className="auth-input auth-select"
                                      value={entry.position || 'before_char'}
                                      onChange={(e) =>
                                        handleUpdateBookEntry(originalIndex, {
                                          position: e.target.value,
                                        })
                                      }
                                    >
                                      <option value="before_char">角色人设前 (Before Character)</option>
                                      <option value="after_char">角色人设后 (After Character)</option>
                                      <option value="at_depth">聊天历史指定深度 (At Depth)</option>
                                    </select>
                                  </div>
                                </div>

                                {/* 行 2：常驻开关 */}
                                <div className="editor-entry-row">
                                  <label className="editor-checkbox-label">
                                    <input
                                      type="checkbox"
                                      checked={!!entry.constant}
                                      onChange={(e) =>
                                        handleUpdateBookEntry(originalIndex, {
                                          constant: e.target.checked,
                                        })
                                      }
                                    />
                                    <span className="font-bold">
                                      ⚡ 常驻激活 (无需关键词触发，每轮对话必发送到模型)
                                    </span>
                                  </label>
                                </div>

                                {/* 行 3：触发关键词管理 */}
                                <div className="editor-entry-field">
                                  <label className="upload-label">
                                    触发关键词 (Keys)
                                    <span className="upload-label-sub">
                                      （对话上下文包含任一词即激活）
                                    </span>
                                  </label>
                                  <EntryKeywordsEditor
                                    keys={keys}
                                    onChange={(nextKeys) =>
                                      handleUpdateBookEntry(originalIndex, { keys: nextKeys })
                                    }
                                  />
                                </div>

                                {/* 行 4：提示词内容 */}
                                <div className="editor-entry-field">
                                  <div className="editor-entry-content-header">
                                    <label className="upload-label">
                                      设定提示词内容 (Content) <span className="req-star">*</span>
                                    </label>
                                    <span className="editor-char-counter mono">
                                      {(entry.content || '').length} 字符
                                    </span>
                                  </div>
                                  <textarea
                                    className="upload-json editor-textarea mono"
                                    rows={4}
                                    value={entry.content || ''}
                                    onChange={(e) =>
                                      handleUpdateBookEntry(originalIndex, {
                                        content: e.target.value,
                                      })
                                    }
                                    placeholder="输入此条目被触发激活时注入给 AI 的设定提示词内容…"
                                  />
                                </div>
                              </div>
                            )}
                          </div>
                        );
                      })
                    ) : (
                      <div className="editor-book-empty-results">
                        <span className="empty-icon">🔍</span>
                        <p>未找到匹配「{bookSearch}」的世界书条目</p>
                        <button
                          type="button"
                          className="btn-ghost-sm"
                          onClick={() => setBookSearch('')}
                        >
                          清除搜索条件
                        </button>
                      </div>
                    )}
                  </div>
                </div>
              )}
            </div>
          )}

          {/* TAB 5: 系统与高级设定 */}
          {activeTab === 'advanced' && (
            <div className="editor-tab-pane">
              <div className="editor-field">
                <label className="upload-label">
                  系统提示词（System Prompt）
                </label>
                <textarea
                  className="upload-json editor-textarea mono"
                  rows={4}
                  value={systemPrompt}
                  onChange={(e) => setSystemPrompt(e.target.value)}
                  placeholder="覆盖默认系统提示词（System Prompt）…"
                />
              </div>

              <div className="editor-field">
                <label className="upload-label">
                  历史后置指令（Post-History Instructions）
                </label>
                <textarea
                  className="upload-json editor-textarea mono"
                  rows={3}
                  value={postHistoryInstructions}
                  onChange={(e) => setPostHistoryInstructions(e.target.value)}
                  placeholder="插入在最后几条历史消息之后的提示词，用于锁死人设语气…"
                />
              </div>

              {/* 世界书快捷入口卡片 */}
              <div className="editor-field">
                <label className="upload-label">关联世界书（World Book / Lorebook）</label>
                <div
                  className="editor-book-card clickable"
                  onClick={() => setActiveTab('book')}
                  role="button"
                  tabIndex={0}
                >
                  <div className="editor-book-info">
                    <span className="book-name font-bold">
                      📚 {characterBook?.name || (characterBook ? '世界书' : '未绑定世界书')}
                    </span>
                    <span className="book-entries mono">
                      {bookEntries.length > 0
                        ? `${bookEntries.length} 个设定词条`
                        : '暂无条目'}
                    </span>
                  </div>
                  <div className="editor-book-desc">
                    {characterBook
                      ? (characterBook.description || '已内嵌世界书设定。点击前往「📚 世界书」专属标签页查看、搜索或编辑全部设定词条。')
                      : '世界书可用于向 AI 注入宏大世界观与背景知识。点击前往「📚 世界书」专属标签页创建或导入。'}
                  </div>
                  <div className="editor-book-link-action">
                    👉 前往「📚 世界书」专属编辑标签页 →
                  </div>
                </div>
              </div>
            </div>
          )}
        </div>

        {/* 底部：版本发布控制与保存操作 */}
        <div className="char-editor-footer">
          {/* 版本控制选择器（仅编辑已有卡片时展示版本选择；新卡片展示初始版本） */}
          {!isNew ? (
            <div className="editor-version-choice-box">
              <div className="editor-version-options">
                <label className={`version-radio-label ${saveMode === 'new_version' ? 'active' : ''}`}>
                  <input
                    type="radio"
                    name="saveMode"
                    value="new_version"
                    checked={saveMode === 'new_version'}
                    onChange={() => setSaveMode('new_version')}
                  />
                  <div className="radio-content">
                    <span className="radio-title">
                      ✨ 发布为新版本（推荐）
                    </span>
                    <div className="version-target-wrap">
                      <span className="ver-tag current mono">v{characterVersion}</span>
                      <span className="ver-arrow">→</span>
                      <input
                        type="text"
                        className="auth-input ver-input mono"
                        value={customVersion}
                        disabled={saveMode !== 'new_version'}
                        onChange={(e) => setCustomVersion(e.target.value)}
                        placeholder="新版本号"
                        title="自定义新版本号"
                      />
                    </div>
                  </div>
                </label>

                <label className={`version-radio-label ${saveMode === 'overwrite' ? 'active' : ''}`}>
                  <input
                    type="radio"
                    name="saveMode"
                    value="overwrite"
                    checked={saveMode === 'overwrite'}
                    onChange={() => setSaveMode('overwrite')}
                  />
                  <div className="radio-content">
                    <span className="radio-title">
                      🔄 覆盖当前版本 (v{characterVersion})
                    </span>
                    <span className="radio-sub">
                      仅覆盖后端数据库；已加入用户角色库的数据不变
                    </span>
                  </div>
                </label>
              </div>

              {/* 覆盖安全说明提示 */}
              {saveMode === 'overwrite' && (
                <div className="editor-safety-banner">
                  💡 <strong>覆盖规则保护</strong>
                  ：覆盖操作仅更新服务器数据库中当前卡片数据。已经将该卡添加至个人角色库的用户，其客户端本地保存的卡片副本保持不变，不会被静默重写。
                </div>
              )}
            </div>
          ) : (
            <div className="editor-new-card-bar">
              <div className="editor-new-card-ver">
                <span className="upload-label" style={{ marginBottom: 0 }}>初始版本：</span>
                <input
                  type="text"
                  className="auth-input ver-input mono"
                  value={customVersion || characterVersion || '1.0'}
                  onChange={(e) => setCustomVersion(e.target.value)}
                  style={{ width: '80px', padding: '4px 10px', height: '32px' }}
                />
              </div>
              <div className="editor-new-card-tip mono">
                * 首次发布将创建新角色卡，并自动记录您为原作者
              </div>
            </div>
          )}

          {/* 按钮操作栏 */}
          <div className="editor-footer-actions">
            <div className="editor-footer-left">
              {!isNew && character?.id && (
                <>
                  {character?.published !== false && (
                    <button
                      type="button"
                      className="btn-danger-ghost"
                      onClick={handleUnpublish}
                      disabled={busy || !isAuthor}
                      title="从社区下架该角色卡并移入草稿箱"
                    >
                      {busy ? '正在下架…' : '📦 下架角色卡'}
                    </button>
                  )}
                  <button
                    type="button"
                    className="btn-danger-ghost"
                    onClick={handleDelete}
                    disabled={busy || !isAuthor}
                    title={character?.published === false ? '彻底删除该草稿' : '彻底删除该角色卡'}
                  >
                    {busy
                      ? '正在删除…'
                      : character?.published === false
                        ? '🗑️ 删除草稿'
                        : '🗑️ 删除角色卡'}
                  </button>
                </>
              )}
            </div>

            <div className="editor-footer-right">
              <button
                type="button"
                className="btn-ghost"
                onClick={onClose}
                disabled={busy}
              >
                {t('common.cancel')}
              </button>
              <button
                type="button"
                className="btn-ghost"
                onClick={() => handleSave(false)}
                disabled={busy || !isAuthor}
                title="保存修改到草稿箱（仅自己可见）"
              >
                {busy ? '正在保存…' : '存为草稿'}
              </button>
              <button
                type="button"
                className="auth-btn editor-primary-save"
                onClick={() => handleSave(true)}
                disabled={busy || !isAuthor}
              >
                {busy
                  ? '正在保存…'
                  : isNew
                    ? '🚀 发布到社区'
                    : saveMode === 'new_version'
                      ? `发布新版本 v${customVersion || getNextVersion(characterVersion)}`
                      : `覆盖更新 (v${characterVersion})`}
              </button>
            </div>
          </div>
        </div>
      </div>
    </div>
  );
}
