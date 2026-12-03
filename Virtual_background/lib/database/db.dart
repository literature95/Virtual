import 'dart:io';
import 'package:postgres/postgres.dart';
import 'package:virtual_background/config.dart';
// 延迟导入：seed.dart 反向依赖 db.dart（循环），延迟加载可打破初始化顺序耦合，
// 且种子数据（大量角色卡文案）只在真正需要落库时才载入内存。
import 'seed.dart' deferred as seed;

/// PostgreSQL 连接池管理器
///
/// 采用降级策略：DB 连接失败时 isAvailable = false，调用方应走内存数据。
class AppDatabase {
  AppDatabase._();
  static final AppDatabase instance = AppDatabase._();

  Pool<void>? _pool;
  bool _isAvailable = false;
  bool _initialized = false;

  bool get isAvailable => _isAvailable;

  Future<Pool<void>?> get connection async {
    if (!_initialized) await init();
    return _pool;
  }

  Future<Pool<void>?> get pool async {
    if (!_initialized) await init();
    return _pool;
  }

  /// 初始化连接池（尝试连接，失败则降级）
  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;

    try {
      final pool = Pool<void>.withEndpoints(
        [
          Endpoint(
            host: AppConfig.dbHost,
            port: AppConfig.dbPort,
            database: AppConfig.dbName,
            username: AppConfig.dbUser,
            password: AppConfig.dbPassword,
          ),
        ],
        settings: const PoolSettings(
          maxConnectionCount: 10,
          sslMode: SslMode.disable,
          connectTimeout: Duration(seconds: 3),
        ),
      );

      // 验证连接可用性
      await pool.execute('SELECT 1').timeout(const Duration(seconds: 3));
      _pool = pool;

      await _ensureTables();
      _isAvailable = true;
      stderr.writeln('[Virtual_background] PostgreSQL connection pool initialized');
      await _seedIfEmpty();
    } catch (e) {
      _isAvailable = false;
      stderr.writeln(
        '[Virtual_background] PostgreSQL unavailable: $e (degraded to memory)',
      );
    }
  }

  /// 空库首次启动时灌入内置种子角色
  ///
  /// 只在 characters 表为空时执行：用户已上传过角色就不再灌，
  /// 避免每次启动把已删除的 demo 数据复活。
  Future<void> _seedIfEmpty() async {
    try {
      final rows = await _pool!.execute('SELECT COUNT(*) AS c FROM characters');
      final count = rows.first.toColumnMap()['c'];
      if (count is num && count > 0) return;
      await seed.loadLibrary();
      await seed.SeedData.instance.writeToDb();
      stderr.writeln(
        '[Virtual_background] seeded characters into empty database',
      );
    } catch (e) {
      stderr.writeln('[Virtual_background] seed skipped: $e');
    }
  }

  Future<void> close() async {
    await _pool?.close();
  }

  /// characters 表的增量列脚本（`ADD COLUMN IF NOT EXISTS`，可重复执行）
  ///
  /// 对齐 `Virtual_app/lib/models/character.dart` 的角色卡字段集：
  /// 长结构化数据一律 JSONB，避免为每个字段单独建模。
  static // 说明：新列不设 DEFAULT —— 旧行即为 NULL，由 CharacterCardMapper 统一兜底为空数组/空
  // 对象，避免把默认值这类无关细节写进 SQL 字符串。
  const List<String> _characterColumnMigrations = [
    'ALTER TABLE characters ADD COLUMN IF NOT EXISTS nickname TEXT',
    // 发布者关联：带登录态发布时回填（「我的角色卡」数据源；旧数据为 NULL）
    'ALTER TABLE characters ADD COLUMN IF NOT EXISTS author_user_id UUID',
    // 发布状态：TRUE=已发布到社区（默认）；FALSE=草稿（仅作者可见，不进社区列表）
    'ALTER TABLE characters ADD COLUMN IF NOT EXISTS published BOOLEAN NOT NULL DEFAULT TRUE',
    'ALTER TABLE characters ADD COLUMN IF NOT EXISTS personality TEXT',
    'ALTER TABLE characters ADD COLUMN IF NOT EXISTS scenario TEXT',
    'ALTER TABLE characters ADD COLUMN IF NOT EXISTS example_messages JSONB',
    'ALTER TABLE characters ADD COLUMN IF NOT EXISTS system_prompt TEXT',
    'ALTER TABLE characters ADD COLUMN IF NOT EXISTS post_history_instructions TEXT',
    'ALTER TABLE characters ADD COLUMN IF NOT EXISTS creator_notes TEXT',
    'ALTER TABLE characters ADD COLUMN IF NOT EXISTS creator TEXT',
    'ALTER TABLE characters ADD COLUMN IF NOT EXISTS character_version TEXT',
    'ALTER TABLE characters ADD COLUMN IF NOT EXISTS source TEXT',
    'ALTER TABLE characters ADD COLUMN IF NOT EXISTS alternate_greetings JSONB',
    'ALTER TABLE characters ADD COLUMN IF NOT EXISTS group_only_greetings JSONB',
    'ALTER TABLE characters ADD COLUMN IF NOT EXISTS extensions JSONB',
    'ALTER TABLE characters ADD COLUMN IF NOT EXISTS creator_notes_multilingual JSONB',
    'ALTER TABLE characters ADD COLUMN IF NOT EXISTS thought_pattern TEXT',
    // --- 角色发布协议 §1（docs/character-publish-design.md）---
    'ALTER TABLE characters ADD COLUMN IF NOT EXISTS character_book JSONB',
    'ALTER TABLE characters ADD COLUMN IF NOT EXISTS raw_card JSONB',
  ];

  /// 确保表存在
  Future<void> _ensureTables() async {
    final conn = _pool!;
    await conn.execute('''
      CREATE TABLE IF NOT EXISTS characters (
        id TEXT NOT NULL,
        character_version TEXT NOT NULL DEFAULT '1.0',
        name TEXT NOT NULL,
        description TEXT,
        avatar_url TEXT,
        tags JSONB DEFAULT '[]',
        greeting TEXT,
        first_message TEXT,
        persona TEXT,
        created_at TIMESTAMPTZ DEFAULT NOW(),
        updated_at TIMESTAMPTZ DEFAULT NOW(),
        PRIMARY KEY (id, character_version)
      )
    ''');
    // --- 角色卡字段扩展（幂等，适配 2026-09-08 之前的旧库） ---
    //
    // 目标：让后端能完整承载 Character Card v2/v3 的结构化人设，
    // 而不是只存一句 persona —— 参见 docs/project-analysis-2026-09-08.md R-1。
    for (final migration in _characterColumnMigrations) {
      await conn.execute(migration);
    }
    // --- 角色发布协议 §1 迁移（幂等） ---
    // 1) 旧行版本回填：复合主键对 NULL 不去重，必须先消除 NULL
    await conn.execute(
      "UPDATE characters SET character_version = '1.0' WHERE character_version IS NULL",
    );
    // 2) 旧库 PK 在 id 上 → 切到复合主键 (id, character_version)；
    //    新库（上方 CREATE TABLE）已是复合主键，跳过。
    await conn.execute(r'''
      DO $$
      DECLARE def TEXT;
      BEGIN
        SELECT pg_get_constraintdef(oid) INTO def
          FROM pg_constraint WHERE conname = 'characters_pkey';
        IF def IS NOT NULL AND def NOT LIKE '%character_version%' THEN
          ALTER TABLE characters DROP CONSTRAINT characters_pkey;
          ALTER TABLE characters ADD PRIMARY KEY (id, character_version);
        END IF;
      END $$;
    ''');
    await conn.execute('''
      CREATE TABLE IF NOT EXISTS app_info (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        version TEXT,
        description TEXT,
        features JSONB DEFAULT '[]',
        download_url TEXT,
        updated_at TIMESTAMPTZ DEFAULT NOW()
      )
    ''');
    await conn.execute('''
      CREATE TABLE IF NOT EXISTS metadata (
        id TEXT PRIMARY KEY,
        payload JSONB NOT NULL,
        updated_at TIMESTAMPTZ DEFAULT NOW()
      )
    ''');
    // --- 账号体系（邮箱注册 + 验证码，见 lib/auth/）---
    await conn.execute('''
      CREATE TABLE IF NOT EXISTS users (
        id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
        email TEXT NOT NULL UNIQUE,
        password_hash TEXT NOT NULL,
        nickname TEXT,
        avatar_url TEXT,
        created_at TIMESTAMPTZ DEFAULT NOW(),
        updated_at TIMESTAMPTZ DEFAULT NOW()
      )
    ''');
    // 个人简介：老库补列（幂等）
    await conn.execute('''
      ALTER TABLE users ADD COLUMN IF NOT EXISTS bio TEXT
    ''');
    // --- 交易底座：用户虚拟币余额（可用 / 托管冻结）---
    // coin_balance 可花余额，注册自动赠送 100（与「虚拟号」同级的用户自带属性）；
    // coin_frozen 是发委托时从可用划入的托管冻结。
    // 两列都带 DEFAULT：新用户走默认值，老用户由 ADD COLUMN 的默认值一次性补齐（同样赠 100）。
    await conn.execute('''
      ALTER TABLE users ADD COLUMN IF NOT EXISTS coin_balance INTEGER NOT NULL DEFAULT 100
    ''');
    await conn.execute('''
      ALTER TABLE users ADD COLUMN IF NOT EXISTS coin_frozen INTEGER NOT NULL DEFAULT 0
    ''');
    await _addCheckConstraint(
      conn,
      'users',
      'users_coin_balance_nonneg',
      'coin_balance >= 0',
    );
    await _addCheckConstraint(
      conn,
      'users',
      'users_coin_frozen_nonneg',
      'coin_frozen >= 0',
    );
    await conn.execute('''
      CREATE TABLE IF NOT EXISTS email_codes (
        email TEXT NOT NULL,
        purpose TEXT NOT NULL DEFAULT 'register',
        code TEXT NOT NULL,
        attempts INT NOT NULL DEFAULT 0,
        expires_at TIMESTAMPTZ NOT NULL,
        created_at TIMESTAMPTZ DEFAULT NOW(),
        PRIMARY KEY (email, purpose)
      )
    ''');
    // --- 社区（发现页信息流，与账号体系联动）---
    await conn.execute('''
      CREATE TABLE IF NOT EXISTS community_posts (
        id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
        user_id UUID NOT NULL,
        type TEXT NOT NULL DEFAULT 'text',
        title TEXT NOT NULL,
        content TEXT NOT NULL DEFAULT '',
        community TEXT NOT NULL DEFAULT '综合',
        tags JSONB DEFAULT '[]',
        character_id TEXT,
        dialogue JSONB,
        location TEXT,
        location_lat DOUBLE PRECISION,
        location_lng DOUBLE PRECISION,
        created_at TIMESTAMPTZ DEFAULT NOW()
      )
    ''');
    // 幂等增量：旧库补 location 列（高德发动态定位）
    for (final col in [
      'location TEXT',
      'location_lat DOUBLE PRECISION',
      'location_lng DOUBLE PRECISION',
    ]) {
      try {
        await conn.execute(
          'ALTER TABLE community_posts ADD COLUMN IF NOT EXISTS $col',
        );
      } catch (_) {}
    }
    await conn.execute('''
      CREATE TABLE IF NOT EXISTS post_likes (
        post_id UUID NOT NULL,
        user_id UUID NOT NULL,
        created_at TIMESTAMPTZ DEFAULT NOW(),
        PRIMARY KEY (post_id, user_id)
      )
    ''');
    await conn.execute('''
      CREATE TABLE IF NOT EXISTS follows (
        follower_id UUID NOT NULL,
        followee_id UUID NOT NULL,
        created_at TIMESTAMPTZ DEFAULT NOW(),
        PRIMARY KEY (follower_id, followee_id)
      )
    ''');
    // --- 社区评论（动态详情页，与账号体系 / 帖子联动）---
    await conn.execute('''
      CREATE TABLE IF NOT EXISTS post_comments (
        id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
        post_id UUID NOT NULL,
        user_id UUID NOT NULL,
        content TEXT NOT NULL,
        created_at TIMESTAMPTZ DEFAULT NOW()
      )
    ''');
    // --- 交易底座：委托订单 ---
    // 发委托 = 校验买家 coin_balance 后把预算划入 coin_frozen（托管冻结）；
    // 状态机与资金流转规则见 lib/order_rules.dart，读写入口见 lib/order_service.dart。
    //
    // 订单号形如 VD20261128-000001：日期（北京时间）+ 全局序列，由数据库默认值生成，
    // 多实例并发也不会重号；序列在回滚时会出现空号，订单号只要求唯一不要求连续。
    await conn.execute('CREATE SEQUENCE IF NOT EXISTS order_no_seq');
    await conn.execute('''
      CREATE TABLE IF NOT EXISTS orders (
        id TEXT PRIMARY KEY DEFAULT (
          'VD' || TO_CHAR(NOW() AT TIME ZONE 'Asia/Shanghai', 'YYYYMMDD')
          || '-' || LPAD(NEXTVAL('order_no_seq')::TEXT, 6, '0')
        ),
        buyer_id UUID NOT NULL REFERENCES users(id),
        creator_id UUID REFERENCES users(id),
        title TEXT NOT NULL,
        description TEXT NOT NULL DEFAULT '',
        budget INTEGER NOT NULL CHECK (budget > 0),
        target_model TEXT,
        -- 内容分级：TRUE=R18，FALSE=SFW（委托广场的分级筛选用）
        is_r18 BOOLEAN NOT NULL DEFAULT FALSE,
        status TEXT NOT NULL DEFAULT 'pending'
          CHECK (status IN ('pending', 'processing', 'delivered', 'completed', 'cancelled')),
        created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
        updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
      )
    ''');
    // 旧库补列（幂等）：内容分级，供委托广场 SFW/R18 筛选
    await conn.execute('''
      ALTER TABLE orders ADD COLUMN IF NOT EXISTS is_r18 BOOLEAN NOT NULL DEFAULT FALSE
    ''');
    for (final index in [
      'idx_orders_buyer ON orders (buyer_id, created_at DESC)',
      'idx_orders_creator ON orders (creator_id, created_at DESC)',
      'idx_orders_status ON orders (status, created_at DESC)',
    ]) {
      await conn.execute('CREATE INDEX IF NOT EXISTS $index');
    }

    // --- 用户数据云端化同步表（会话、消息、世界书）---
    await conn.execute(conversationsTableSql);
    await conn.execute(messagesTableSql);
    await conn.execute(userLorebooksTableSql);
    for (final index in syncIndexesSql) {
      await conn.execute(index);
    }
  }

  /// 会话表建表 SQL
  static const String conversationsTableSql = '''
    CREATE TABLE IF NOT EXISTS conversations (
      id TEXT NOT NULL,
      user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
      character_id TEXT NOT NULL,
      title TEXT NOT NULL DEFAULT '',
      is_pinned BOOLEAN NOT NULL DEFAULT FALSE,
      unread_count INT NOT NULL DEFAULT 0,
      last_message TEXT,
      data JSONB DEFAULT '{}',
      updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
      created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
      PRIMARY KEY (id, user_id)
    )
  ''';

  /// 消息表建表 SQL
  static const String messagesTableSql = '''
    CREATE TABLE IF NOT EXISTS messages (
      id TEXT NOT NULL,
      conversation_id TEXT NOT NULL,
      user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
      role TEXT NOT NULL,
      content TEXT NOT NULL,
      reasoning TEXT,
      data JSONB DEFAULT '{}',
      created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
      PRIMARY KEY (id, user_id)
    )
  ''';

  /// 用户独立世界书表建表 SQL
  static const String userLorebooksTableSql = '''
    CREATE TABLE IF NOT EXISTS user_lorebooks (
      id TEXT NOT NULL,
      user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
      name TEXT NOT NULL,
      description TEXT NOT NULL DEFAULT '',
      entries JSONB NOT NULL DEFAULT '[]',
      data JSONB DEFAULT '{}',
      created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
      updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
      PRIMARY KEY (id, user_id)
    )
  ''';

  /// 复合与查询索引
  static const List<String> syncIndexesSql = [
    'CREATE INDEX IF NOT EXISTS idx_conversations_user ON conversations (user_id, updated_at DESC)',
    'CREATE INDEX IF NOT EXISTS idx_messages_conv ON messages (conversation_id, created_at ASC)',
    'CREATE INDEX IF NOT EXISTS idx_messages_user ON messages (user_id)',
    'CREATE INDEX IF NOT EXISTS idx_lorebooks_user ON user_lorebooks (user_id, updated_at DESC)',
  ];

  /// 幂等补 CHECK 约束：`ADD CONSTRAINT` 不能重复执行，先查 pg_constraint 再加。
  /// [table] / [name] / [expr] 只来自本文件内的常量，不拼接任何外部输入。
  Future<void> _addCheckConstraint(
    Session conn,
    String table,
    String name,
    String expr,
  ) async {
    await conn.execute('''
DO \$\$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = '$name') THEN
    ALTER TABLE $table ADD CONSTRAINT $name CHECK ($expr);
  END IF;
END \$\$
''');
  }
}
