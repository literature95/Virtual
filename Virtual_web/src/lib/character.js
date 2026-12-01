// ── 标准角色卡（CCv2 / CCv3 规范）字段规范与标准化函数 ──
//
// 权威规范采用全小写下划线（snake_case）标准，保证与 SillyTavern / CCv2 / CCv3
// 及后端 API 完全一致。为兼容前端既有代码，同时附加驼峰式（camelCase）别名。

/**
 * 解析 Tavern 格式的 mes_example 文本为结构化消息列表
 * @param {string} raw
 * @returns {Array<{ role: string, name: string, message: string }>}
 */
export function parseExampleMessages(raw) {
  if (!raw || typeof raw !== 'string' || !raw.trim()) return [];
  const lines = raw.split('\n');
  const out = [];
  const headerRegex = /^<START>\s*$/i;
  const userRegex = /^\{\{user\}\}\s*:\s*(.*)$/i;
  const charRegex = /^\{\{char\}\}\s*:\s*(.*)$/i;
  const namedRegex = /^([^:\n]{1,32})\s*:\s*(.*)$/;

  let currentRole = '';
  let currentName = '';
  let currentBuffer = [];

  const flush = () => {
    if (currentBuffer.length > 0) {
      out.push({
        role: currentRole || 'char',
        name: currentName,
        message: currentBuffer.join('\n').trim(),
      });
      currentBuffer = [];
    }
  };

  for (const line of lines) {
    if (headerRegex.test(line.trim())) {
      flush();
      continue;
    }
    const userMatch = userRegex.exec(line);
    if (userMatch) {
      flush();
      currentRole = 'user';
      currentName = '{{user}}';
      currentBuffer.push(userMatch[1]);
      continue;
    }
    const charMatch = charRegex.exec(line);
    if (charMatch) {
      flush();
      currentRole = 'char';
      currentName = '{{char}}';
      currentBuffer.push(charMatch[1]);
      continue;
    }
    const namedMatch = namedRegex.exec(line);
    if (namedMatch && ['system', 'assistant', 'user'].includes(namedMatch[1].trim().toLowerCase())) {
      flush();
      currentRole = namedMatch[1].trim().toLowerCase();
      currentName = namedMatch[1].trim();
      currentBuffer.push(namedMatch[2]);
      continue;
    }
    if (currentBuffer.length > 0) {
      currentBuffer.push(line);
    }
  }
  flush();
  return out;
}

/**
 * 将结构化消息列表格式化为 mes_example 文本
 * @param {Array<{ role: string, name?: string, message: string }>} list
 * @returns {string}
 */
export function formatExampleMessages(list) {
  if (!Array.isArray(list) || list.length === 0) return '';
  const blocks = [];
  let currentBlock = [];

  for (const m of list) {
    const role = (m.role || '').toLowerCase();
    const tag = role === 'user' ? '{{user}}' : (m.name || '{{char}}');
    if (currentBlock.length === 0) {
      currentBlock.push('<START>');
    }
    currentBlock.push(`${tag}: ${m.message || ''}`);
  }
  if (currentBlock.length > 0) {
    blocks.push(currentBlock.join('\n'));
  }
  return blocks.join('\n');
}

/**
 * 计算立绘缩略图 URL（WebP 格式）
 * @param {string} url
 * @returns {string}
 */
export function getAvatarThumbUrl(url) {
  if (!url || typeof url !== 'string') return '';
  if (url.endsWith('.thumb.webp')) return url;
  if (url.endsWith('.webp')) return url.replace(/\.webp$/, '.thumb.webp');
  return url.replace(/\.[a-zA-Z0-9]+$/, '.thumb.webp');
}

/**
 * 将后端返回或外部导入的角色卡数据标准化为完整 28 字段结构
 * 权威标准为 snake_case，并提供 camelCase 镜像别名保证向前兼容。
 *
 * @param {Object} raw
 * @returns {Object}
 */
export function normalizeCharacter(raw) {
  if (!raw || typeof raw !== 'object') {
    return createEmptyCharacter();
  }

  // 兼容 CCv2 外层信封结构 { spec: 'chara_card_v2', data: { ... } }
  const data = (raw.data && typeof raw.data === 'object') ? raw.data : raw;

  const id = String(raw.id ?? data.id ?? '');
  const name = String(data.name ?? raw.name ?? '').trim();
  const description = String(data.description ?? raw.description ?? '');

  // 权威字段：personality（短名 persona 仅作兼容兜底）
  const personality = String(
    data.personality ?? raw.personality ?? data.persona ?? raw.persona ?? ''
  );

  // 权威字段：first_mes（兼容 first_message, firstMessage, greeting）
  const firstMes = String(
    data.first_mes ??
      raw.first_mes ??
      data.first_message ??
      raw.first_message ??
      data.firstMessage ??
      raw.firstMessage ??
      data.greeting ??
      raw.greeting ??
      ''
  );

  const scenario = String(data.scenario ?? raw.scenario ?? '');

  // 示例对话解析
  const rawMesExample = String(
    data.mes_example ?? raw.mes_example ?? data.mesExample ?? raw.mesExample ?? ''
  );

  let exampleMessages = [];
  const rawExampleList = data.example_messages ?? raw.example_messages ?? data.exampleMessages ?? raw.exampleMessages;
  if (Array.isArray(rawExampleList) && rawExampleList.length > 0) {
    exampleMessages = rawExampleList.map((m) => ({
      name: String(m.name ?? ''),
      role: String(m.role ?? 'char'),
      message: String(m.message ?? ''),
    }));
  } else if (rawMesExample.trim()) {
    exampleMessages = parseExampleMessages(rawMesExample);
  }

  const mesExample = rawMesExample || formatExampleMessages(exampleMessages);

  const creatorNotes = String(
    data.creator_notes ?? raw.creator_notes ?? data.creatorNotes ?? raw.creatorNotes ?? ''
  );
  const systemPrompt = String(
    data.system_prompt ?? raw.system_prompt ?? data.systemPrompt ?? raw.systemPrompt ?? ''
  );
  const postHistoryInstructions = String(
    data.post_history_instructions ??
      raw.post_history_instructions ??
      data.postHistoryInstructions ??
      raw.postHistoryInstructions ??
      ''
  );

  const tags = Array.isArray(data.tags ?? raw.tags)
    ? (data.tags ?? raw.tags).map(String)
    : [];

  const creator = String(data.creator ?? raw.creator ?? '');
  const characterVersion = String(
    data.character_version ??
      raw.character_version ??
      data.characterVersion ??
      raw.characterVersion ??
      '1.0'
  );

  const rawAltGreetings =
    data.alternate_greetings ??
    raw.alternate_greetings ??
    data.alternateGreetings ??
    raw.alternateGreetings;
  const alternateGreetings = Array.isArray(rawAltGreetings)
    ? rawAltGreetings.map(String)
    : [];

  const rawBook =
    data.character_book ??
    raw.character_book ??
    data.characterBook ??
    raw.characterBook;
  const characterBook = (rawBook && typeof rawBook === 'object') ? rawBook : null;

  const rawExt = data.extensions ?? raw.extensions;
  const extensions = (rawExt && typeof rawExt === 'object') ? rawExt : {};

  const avatarUrl = String(
    data.avatar_url ?? raw.avatar_url ?? data.avatarUrl ?? raw.avatarUrl ?? ''
  );
  const avatarThumbUrl = String(
    data.avatar_thumb_url ?? raw.avatar_thumb_url ?? data.avatarThumbUrl ?? raw.avatarThumbUrl ?? ''
  ) || getAvatarThumbUrl(avatarUrl);

  const authorUserId = raw.author_user_id ?? raw.authorUserId ?? null;
  const authorNickname = String(raw.author_nickname ?? raw.authorNickname ?? '');
  const authorAvatar = String(raw.author_avatar ?? raw.authorAvatar ?? '');

  const updatedAt = raw.updated_at ?? raw.updatedAt ?? null;
  const popularity = typeof raw.popularity === 'number' ? raw.popularity : 0;
  const published =
    typeof raw.published === 'boolean'
      ? raw.published
      : raw.published === 0 || raw.published === '0'
        ? false
        : true;

  const rawNotesMulti =
    data.creator_notes_multilingual ??
    raw.creator_notes_multilingual ??
    data.creatorNotesMultilingual ??
    raw.creatorNotesMultilingual;
  const creatorNotesMultilingual =
    (rawNotesMulti && typeof rawNotesMulti === 'object') ? rawNotesMulti : {};

  const thoughtPattern = String(
    data.thought_pattern ?? raw.thought_pattern ?? data.thoughtPattern ?? raw.thoughtPattern ?? ''
  );

  const source = Array.isArray(data.source ?? raw.source)
    ? (data.source ?? raw.source).map(String)
    : [];

  const assets = Array.isArray(data.assets ?? raw.assets)
    ? (data.assets ?? raw.assets)
    : [];

  return {
    // 权威 snake_case 字段（全量 28 个）
    id,
    name,
    description,
    personality,
    first_mes: firstMes,
    scenario,
    mes_example: mesExample,
    creator_notes: creatorNotes,
    system_prompt: systemPrompt,
    post_history_instructions: postHistoryInstructions,
    tags,
    creator,
    character_version: characterVersion,
    alternate_greetings: alternateGreetings,
    character_book: characterBook,
    extensions,
    avatar_url: avatarUrl,
    avatar_thumb_url: avatarThumbUrl,
    author_user_id: authorUserId,
    author_nickname: authorNickname,
    author_avatar: authorAvatar,
    updated_at: updatedAt,
    popularity,
    published,
    creator_notes_multilingual: creatorNotesMultilingual,
    thought_pattern: thoughtPattern,
    source,
    assets,
    example_messages: exampleMessages,

    // 驼峰式镜像别名（向后兼容既有代码）
    avatarUrl,
    avatarThumbUrl,
    characterVersion,
    alternateGreetings,
    creatorNotes,
    systemPrompt,
    postHistoryInstructions,
    characterBook,
    authorUserId,
    authorNickname,
    authorAvatar,
    updatedAt,
    creatorNotesMultilingual,
    thoughtPattern,
    firstMessage: firstMes,
    greeting: firstMes,
    persona: personality,
    exampleMessages,
  };
}

/**
 * 创建标准空角色卡
 */
export function createEmptyCharacter() {
  return {
    id: '',
    name: '',
    description: '',
    personality: '',
    first_mes: '',
    scenario: '',
    mes_example: '',
    creator_notes: '',
    system_prompt: '',
    post_history_instructions: '',
    tags: [],
    creator: '',
    character_version: '1.0',
    alternate_greetings: [],
    character_book: null,
    extensions: {},
    avatar_url: '',
    avatar_thumb_url: '',
    author_user_id: null,
    author_nickname: '',
    author_avatar: '',
    updated_at: null,
    popularity: 0,
    published: true,
    creator_notes_multilingual: {},
    thought_pattern: '',
    source: [],
    assets: [],
    example_messages: [],

    avatarUrl: '',
    avatarThumbUrl: '',
    characterVersion: '1.0',
    alternateGreetings: [],
    creatorNotes: '',
    systemPrompt: '',
    postHistoryInstructions: '',
    characterBook: null,
    authorUserId: null,
    authorNickname: '',
    authorAvatar: '',
    updatedAt: null,
    creatorNotesMultilingual: {},
    thoughtPattern: '',
    firstMessage: '',
    greeting: '',
    persona: '',
    exampleMessages: [],
  };
}
