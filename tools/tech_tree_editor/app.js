(() => {
  "use strict";

  const STORAGE_KEY = "spacegladiator_tech_tree_editor_v1";
  const GRID_STEP = 20;
  const MAX_HISTORY = 100;
  const RADIAL_RING_STEP = 120;
  const RADIAL_RING_COUNT = 80;
  const RADIAL_MAJOR_EVERY = 5;
  const RADIAL_SPOKE_STEP_DEG = 22.5;
  const RADIAL_SPOKE_COUNT = Math.round(360 / RADIAL_SPOKE_STEP_DEG);

  const BRANCHES = [
    { id: "neutral", name: "중립 / 공용", color: "#8ea2c6" },
    { id: "aerobatics", name: "곡예 / 회피", color: "#45e6ff" },
    { id: "shield", name: "실드 / 방호", color: "#6ea8ff" },
    { id: "wrap", name: "래핑 / 기동", color: "#44f5a8" },
    { id: "fever", name: "피버 / 화력", color: "#ffcf54" },
    { id: "armor", name: "장갑 / 반격", color: "#ff7c5c" },
    { id: "grid", name: "그리드 / 전력", color: "#b07cff" },
    { id: "weapon", name: "무기 특화", color: "#ff5c7c" },
  ];

  const TIER_META = {
    start: { label: "START", defaultCost: 0, radius: 28 },
    small: { label: "SMALL", defaultCost: 1, radius: 15 },
    medium: { label: "MEDIUM", defaultCost: 2, radius: 22 },
    large: { label: "LARGE", defaultCost: 3, radius: 30 },
  };

  const STAT_KEYS = [
    { key: "maxShield", label: "최대 실드 (maxShield)" },
    { key: "shieldRegen", label: "실드 재생 (shieldRegen)" },
    { key: "shieldRegenBatteryCost", label: "실드 재생 소모 (shieldRegenBatteryCost)" },
    { key: "shieldRegenDelayMod", label: "실드 재생 지연 증감 (shieldRegenDelayMod)" },
    { key: "maxArmor", label: "최대 장갑 (maxArmor)" },
    { key: "maxHull", label: "최대 선체 (maxHull)" },
    { key: "maxBattery", label: "최대 배터리 (maxBattery)" },
    { key: "batteryRecharge", label: "배터리 충전 (batteryRecharge)" },
    { key: "weight", label: "기체 무게 (weight)" },
    { key: "thrust", label: "추진력 (thrust)" },
    { key: "thrustBatteryCost", label: "가속 배터리 소모 (thrustBatteryCost)" },
    { key: "boostThrust", label: "부스트 추진 (boostThrust)" },
    { key: "boostDuration", label: "부스트 지속 (boostDuration)" },
    { key: "brake", label: "브레이크 (brake)" },
    { key: "boostCost", label: "부스트 소모 (boostCost)" },
    { key: "turnSpeed", label: "선회 속도 (turnSpeed)" },
    { key: "wrapBonusSpeed", label: "래핑 가속 (wrapBonusSpeed)" },
    { key: "damageMult", label: "무기 피해 배율 (damageMult)" },
    { key: "cooldownMult", label: "쿨다운 배율 (cooldownMult)" },
    { key: "feverThreshold", label: "피버 진입 기준 (feverThreshold)" },
    { key: "feverMultiplier", label: "피버 배율 (feverMultiplier)" },
    { key: "scoreMultiplier", label: "GP 획득 배율 (scoreMultiplier)" },
    { key: "duplicateBatteryPenalty", label: "중복 배터리 할증 (duplicateBatteryPenalty)" },
    { key: "rotationUnlocked", label: "모듈 회전 해금 (rotationUnlocked)" },
    { key: "extraGridCells", label: "추가 그리드 칸 (extraGridCells)" },
    { key: "custom", label: "커스텀 키 (custom)" },
  ];

  const DEFAULT_CHASSIS = [
    { id: "striker", code: "STR-01", name: "스트라이커 MK-I", color: "#45e6ff" },
    { id: "vanguard", code: "VNG-02", name: "뱅가드", color: "#ff7c5c" },
    { id: "reaper", code: "RPR-03", name: "리퍼", color: "#b07cff" },
    { id: "juggernaut", code: "JUG-04", name: "저거넛", color: "#ffcf54" },
    { id: "hive", code: "HIV-05", name: "하이브", color: "#44f5a8" },
    { id: "aegis", code: "AEG-06", name: "이지스", color: "#6ea8ff" },
    { id: "destroyer", code: "DST-07", name: "디스트로이어", color: "#ff5c7c" },
    { id: "specter", code: "SPC-08", name: "스펙터", color: "#45f0df" },
  ];

  function deepClone(obj) {
    return JSON.parse(JSON.stringify(obj));
  }

  function edgeKey(a, b) {
    return a < b ? `${a}::${b}` : `${b}::${a}`;
  }

  function snapToGrid(val) {
    const snapped = Math.round(val / GRID_STEP) * GRID_STEP;
    return snapped === 0 ? 0 : snapped;
  }

  function createDefaultProject() {
    const chassis = deepClone(DEFAULT_CHASSIS);

    // PoE-style 8 outer starting nodes arranged in a clean octagonal ring (radius 600, 45deg step)
    const radius = 600;
    const startConfigs = [
      { id: "start_striker", name: "스트라이커", chassisId: "striker", branch: "aerobatics", deg: -90 },
      { id: "start_vanguard", name: "뱅가드", chassisId: "vanguard", branch: "armor", deg: -45 },
      { id: "start_reaper", name: "리퍼", chassisId: "reaper", branch: "armor", deg: 0 },
      { id: "start_juggernaut", name: "저거넛", chassisId: "juggernaut", branch: "armor", deg: 45 },
      { id: "start_hive", name: "하이브", chassisId: "hive", branch: "grid", deg: 90 },
      { id: "start_aegis", name: "이지스", chassisId: "aegis", branch: "shield", deg: 135 },
      { id: "start_destroyer", name: "디스트로이어", chassisId: "destroyer", branch: "weapon", deg: 180 },
      { id: "start_specter", name: "스펙터", chassisId: "specter", branch: "aerobatics", deg: -135 },
    ];

    const nodes = startConfigs.map((cfg) => {
      const rad = (cfg.deg * Math.PI) / 180;
      const ch = chassis.find((c) => c.id === cfg.chassisId);
      return {
        id: cfg.id,
        name: cfg.name,
        tier: "start",
        chassisId: cfg.chassisId,
        branch: cfg.branch,
        cost: 0,
        x: snapToGrid(Math.cos(rad) * radius),
        y: snapToGrid(Math.sin(rad) * radius),
        icon: "",
        description: `${ch ? ch.name : cfg.chassisId} 기본 스타팅 코어`,
        customEffect: "",
        modifiers: [],
      };
    });

    return {
      version: 1,
      chassis,
      nodes,
      edges: [],
    };
  }

  function buildAdjacencyFromProject(project) {
    const adj = new Map();
    for (const n of project.nodes || []) {
      adj.set(n.id, []);
    }
    for (const e of project.edges || []) {
      if (adj.has(e.from) && adj.has(e.to)) {
        adj.get(e.from).push(e.to);
        adj.get(e.to).push(e.from);
      }
    }
    return adj;
  }

  function validateTreeData(project) {
    const issues = [];
    const nodes = Array.isArray(project?.nodes) ? project.nodes : [];
    const edges = Array.isArray(project?.edges) ? project.edges : [];
    const chassisList = Array.isArray(project?.chassis) ? project.chassis : [];
    const chassisIds = new Set(chassisList.map((c) => c.id));
    const nodeIds = new Set(nodes.map((n) => n.id));

    const idCounts = new Map();
    for (const n of nodes) {
      idCounts.set(n.id, (idCounts.get(n.id) || 0) + 1);
    }
    for (const [id, count] of idCounts.entries()) {
      if (count > 1) {
        issues.push({ level: "err", nodeId: id, text: `중복된 노드 ID: ${id} (${count}개)` });
      }
    }

    const starts = nodes.filter((n) => n.tier === "start");
    if (starts.length === 0) {
      issues.push({ level: "err", nodeId: null, text: "스타팅 노드가 최소 1개 이상 필요합니다." });
    }

    const startCountByChassis = new Map();
    for (const ch of chassisList) {
      startCountByChassis.set(ch.id, 0);
    }
    for (const s of starts) {
      if (s.chassisId && startCountByChassis.has(s.chassisId)) {
        startCountByChassis.set(s.chassisId, startCountByChassis.get(s.chassisId) + 1);
      }
    }
    for (const ch of chassisList) {
      if ((startCountByChassis.get(ch.id) || 0) === 0) {
        issues.push({ level: "warn", nodeId: null, text: `스타팅 노드가 없는 섀시: ${ch.name} (${ch.id})` });
      }
    }

    const adj = buildAdjacencyFromProject(project);
    const reachable = new Set(starts.map((s) => s.id));
    const queue = starts.map((s) => s.id);
    while (queue.length > 0) {
      const cur = queue.shift();
      for (const nb of adj.get(cur) || []) {
        if (!reachable.has(nb)) {
          reachable.add(nb);
          queue.push(nb);
        }
      }
    }

    for (const n of nodes) {
      if (!n.id || !String(n.id).trim()) {
        issues.push({ level: "err", nodeId: n.id, text: "ID가 비어 있는 노드가 있습니다." });
      }
      if (!n.name || !String(n.name).trim()) {
        issues.push({ level: "warn", nodeId: n.id, text: `이름이 비어 있음 (${n.id})` });
      }
      if (n.tier === "start") {
        if (!n.chassisId) {
          issues.push({ level: "warn", nodeId: n.id, text: `소속 섀시 미지정 스타팅 (${n.name})` });
        } else if (!chassisIds.has(n.chassisId)) {
          issues.push({
            level: "err",
            nodeId: n.id,
            text: `존재하지 않는 섀시 참조: ${n.chassisId} (${n.name})`,
          });
        }
      }
      if (n.tier !== "start" && !reachable.has(n.id)) {
        issues.push({ level: "warn", nodeId: n.id, text: `스타팅과 연결 끊김: ${n.name} (${n.id})` });
      }
    }

    for (const e of edges) {
      if (!nodeIds.has(e.from) || !nodeIds.has(e.to)) {
        issues.push({
          level: "warn",
          nodeId: nodeIds.has(e.from) ? e.from : nodeIds.has(e.to) ? e.to : null,
          text: `존재하지 않는 노드를 가리키는 연결선: ${e.from} ↔ ${e.to}`,
        });
      }
    }

    return issues;
  }

  function luaEscape(str) {
    return String(str || "")
      .replace(/\\/g, "\\\\")
      .replace(/"/g, '\\"')
      .replace(/\r?\n/g, "\\n");
  }

  function luaValue(val) {
    if (typeof val === "number") return String(val);
    if (typeof val === "boolean") return val ? "true" : "false";
    if (val === "true" || val === "false") return val;
    return `"${luaEscape(val)}"`;
  }

  function generateLuaExport(project) {
    const lines = [];
    lines.push("-- Generated by SpaceGladiator Tech Tree Editor (tools/tech_tree_editor/index.html)");
    lines.push("-- PoE-style Neutral Core permanent progression tree data.");
    lines.push("-- Each chassis can have one or more starting nodes (tier = \"start\").");
    lines.push("");
    lines.push("local TechTreeData = {}");
    lines.push("");

    lines.push("TechTreeData.chassis = {");
    for (const ch of project.chassis || []) {
      lines.push(
        `    { id = "${luaEscape(ch.id)}", code = "${luaEscape(ch.code)}", name = "${luaEscape(ch.name)}", color = "${luaEscape(ch.color)}" },`
      );
    }
    lines.push("}");
    lines.push("");

    lines.push("TechTreeData.nodes = {");
    for (const n of project.nodes || []) {
      lines.push("    {");
      lines.push(`        id = "${luaEscape(n.id)}",`);
      lines.push(`        name = "${luaEscape(n.name)}",`);
      lines.push(`        tier = "${luaEscape(n.tier)}",`);
      if (n.tier === "start" && n.chassisId) {
        lines.push(`        chassisId = "${luaEscape(n.chassisId)}",`);
      }
      lines.push(`        branch = "${luaEscape(n.branch || "neutral")}",`);
      lines.push(`        cost = ${Number(n.cost) || 0},`);
      lines.push(`        x = ${Math.round(n.x) || 0},`);
      lines.push(`        y = ${Math.round(n.y) || 0},`);
      lines.push(`        icon = "${luaEscape(n.icon || "")}",`);
      lines.push(`        description = "${luaEscape(n.description || "")}",`);
      lines.push(`        customEffect = "${luaEscape(n.customEffect || "")}",`);
      const mods = (n.modifiers || []).filter((m) => String(m.stat || "").trim() !== "");
      if (mods.length === 0) {
        lines.push("        modifiers = {},");
      } else {
        lines.push("        modifiers = {");
        for (const m of mods) {
          lines.push(
            `            { stat = "${luaEscape(m.stat)}", op = "${luaEscape(m.op)}", value = ${luaValue(m.value)} },`
          );
        }
        lines.push("        },");
      }
      lines.push("    },");
    }
    lines.push("}");
    lines.push("");

    lines.push("TechTreeData.edges = {");
    for (const e of project.edges || []) {
      lines.push(`    { from = "${luaEscape(e.from)}", to = "${luaEscape(e.to)}" },`);
    }
    lines.push("}");
    lines.push("");

    lines.push("TechTreeData.chassisById = {}");
    lines.push("for _, ch in ipairs(TechTreeData.chassis) do");
    lines.push("    TechTreeData.chassisById[ch.id] = ch");
    lines.push("end");
    lines.push("");
    lines.push("TechTreeData.byId = {}");
    lines.push("TechTreeData.startsByChassis = {}");
    lines.push("TechTreeData.adjacency = {}");
    lines.push("");
    lines.push("for _, node in ipairs(TechTreeData.nodes) do");
    lines.push("    TechTreeData.byId[node.id] = node");
    lines.push("    TechTreeData.adjacency[node.id] = {}");
    lines.push("    if node.tier == \"start\" and node.chassisId then");
    lines.push("        if not TechTreeData.startsByChassis[node.chassisId] then");
    lines.push("            TechTreeData.startsByChassis[node.chassisId] = {}");
    lines.push("        end");
    lines.push("        local list = TechTreeData.startsByChassis[node.chassisId]");
    lines.push("        list[#list + 1] = node.id");
    lines.push("    end");
    lines.push("end");
    lines.push("");
    lines.push("for _, edge in ipairs(TechTreeData.edges) do");
    lines.push("    if TechTreeData.adjacency[edge.from] and TechTreeData.adjacency[edge.to] then");
    lines.push("        local a = TechTreeData.adjacency[edge.from]");
    lines.push("        local b = TechTreeData.adjacency[edge.to]");
    lines.push("        a[#a + 1] = edge.to");
    lines.push("        b[#b + 1] = edge.from");
    lines.push("    end");
    lines.push("end");
    lines.push("");
    lines.push("function TechTreeData.getChassis(id)");
    lines.push("    return TechTreeData.chassisById[id]");
    lines.push("end");
    lines.push("");
    lines.push("function TechTreeData.get(id)");
    lines.push("    return TechTreeData.byId[id]");
    lines.push("end");
    lines.push("");
    lines.push("function TechTreeData.getStartsForChassis(chassisId)");
    lines.push("    return TechTreeData.startsByChassis[chassisId] or {}");
    lines.push("end");
    lines.push("");
    lines.push("function TechTreeData.getNeighbors(id)");
    lines.push("    return TechTreeData.adjacency[id] or {}");
    lines.push("end");
    lines.push("");
    lines.push("return TechTreeData");
    lines.push("");

    return lines.join("\n");
  }

  function tokenizeLua(src) {
    const tokens = [];
    const len = src.length;
    let i = 0;

    while (i < len) {
      const ch = src[i];
      if (ch === " " || ch === "\t" || ch === "\r" || ch === "\n") {
        i += 1;
        continue;
      }

      // Comments (--[[...]] or -- ...)
      if (ch === "-" && src[i + 1] === "-") {
        i += 2;
        if (src[i] === "[") {
          let eqCount = 0;
          let j = i + 1;
          while (src[j] === "=") {
            eqCount += 1;
            j += 1;
          }
          if (src[j] === "[") {
            const closeSeq = `]${"=".repeat(eqCount)}]`;
            const closeIdx = src.indexOf(closeSeq, j + 1);
            i = closeIdx >= 0 ? closeIdx + closeSeq.length : len;
            continue;
          }
        }
        while (i < len && src[i] !== "\n") {
          i += 1;
        }
        continue;
      }

      // Long bracket string [[...]] / [=[...]=]
      if (ch === "[") {
        let eqCount = 0;
        let j = i + 1;
        while (src[j] === "=") {
          eqCount += 1;
          j += 1;
        }
        if (src[j] === "[") {
          const closeSeq = `]${"=".repeat(eqCount)}]`;
          let start = j + 1;
          if (src[start] === "\r" && src[start + 1] === "\n") start += 2;
          else if (src[start] === "\n") start += 1;
          const closeIdx = src.indexOf(closeSeq, start);
          if (closeIdx < 0) {
            throw new Error("닫히지 않은 Lua 블록 문자열입니다.");
          }
          tokens.push({ type: "string", value: src.slice(start, closeIdx) });
          i = closeIdx + closeSeq.length;
          continue;
        }
      }

      // Quoted string
      if (ch === '"' || ch === "'") {
        const quote = ch;
        i += 1;
        let out = "";
        while (i < len && src[i] !== quote) {
          if (src[i] === "\\") {
            i += 1;
            const esc = src[i];
            if (esc === "n") out += "\n";
            else if (esc === "r") out += "\r";
            else if (esc === "t") out += "\t";
            else if (esc === "\\") out += "\\";
            else if (esc === '"') out += '"';
            else if (esc === "'") out += "'";
            else if (esc >= "0" && esc <= "9") {
              let digits = esc;
              while (digits.length < 3 && src[i + 1] >= "0" && src[i + 1] <= "9") {
                i += 1;
                digits += src[i];
              }
              out += String.fromCharCode(parseInt(digits, 10));
            } else {
              out += esc || "";
            }
          } else {
            out += src[i];
          }
          i += 1;
        }
        if (src[i] !== quote) {
          throw new Error("닫히지 않은 문자열 리터럴입니다.");
        }
        i += 1;
        tokens.push({ type: "string", value: out });
        continue;
      }

      // Numbers (including leading minus)
      if (
        (ch >= "0" && ch <= "9") ||
        ((ch === "-" || ch === "+") && ((src[i + 1] >= "0" && src[i + 1] <= "9") || src[i + 1] === "."))
      ) {
        const numMatch = src.slice(i).match(/^[+-]?(?:0[xX][0-9a-fA-F]+|\d+(?:\.\d*)?(?:[eE][+-]?\d+)?|\.\d+(?:[eE][+-]?\d+)?)/);
        if (numMatch) {
          tokens.push({ type: "number", value: Number(numMatch[0]) });
          i += numMatch[0].length;
          continue;
        }
      }

      // Identifiers & keywords
      if ((ch >= "a" && ch <= "z") || (ch >= "A" && ch <= "Z") || ch === "_") {
        let j = i + 1;
        while (
          j < len &&
          ((src[j] >= "a" && src[j] <= "z") ||
            (src[j] >= "A" && src[j] <= "Z") ||
            (src[j] >= "0" && src[j] <= "9") ||
            src[j] === "_")
        ) {
          j += 1;
        }
        const word = src.slice(i, j);
        if (word === "true" || word === "false") {
          tokens.push({ type: "boolean", value: word === "true" });
        } else if (word === "nil") {
          tokens.push({ type: "nil", value: null });
        } else {
          tokens.push({ type: "ident", value: word });
        }
        i = j;
        continue;
      }

      // Punctuation
      if ("{}[]=,.;".includes(ch)) {
        tokens.push({ type: "punct", value: ch });
        i += 1;
        continue;
      }

      i += 1;
    }

    return tokens;
  }

  function parseLuaTableLiteral(tokens, startPos) {
    let pos = startPos;
    const peek = (offset = 0) => tokens[pos + offset] || null;
    const consume = () => tokens[pos++] || null;

    function parseValue() {
      const tok = peek();
      if (!tok) throw new Error("예상치 못한 Lua 입력 끝입니다.");
      if (tok.type === "string" || tok.type === "number" || tok.type === "boolean" || tok.type === "nil") {
        consume();
        return tok.value;
      }
      if (tok.type === "punct" && tok.value === "{") {
        return parseTable();
      }
      throw new Error(`지원하지 않는 Lua 값 토큰: ${tok.type} (${tok.value})`);
    }

    function parseTable() {
      const open = consume();
      if (!open || open.type !== "punct" || open.value !== "{") {
        throw new Error("테이블 시작 '{'가 필요합니다.");
      }

      const arrayItems = [];
      const objectEntries = {};
      let hasNamed = false;
      let hasArray = false;

      while (true) {
        const cur = peek();
        if (!cur) throw new Error("닫히지 않은 Lua 테이블 '{'입니다.");
        if (cur.type === "punct" && cur.value === "}") {
          consume();
          break;
        }

        const next = peek(1);
        if (cur.type === "punct" && cur.value === "[") {
          consume();
          const key = parseValue();
          const closeBracket = consume();
          const eq = consume();
          if (!closeBracket || closeBracket.value !== "]" || !eq || eq.value !== "=") {
            throw new Error("Lua 테이블 [key] = value 문법 오류입니다.");
          }
          objectEntries[String(key)] = parseValue();
          hasNamed = true;
        } else if (cur.type === "ident" && next && next.type === "punct" && next.value === "=") {
          consume();
          consume();
          objectEntries[cur.value] = parseValue();
          hasNamed = true;
        } else {
          arrayItems.push(parseValue());
          hasArray = true;
        }

        const sep = peek();
        if (sep && sep.type === "punct" && (sep.value === "," || sep.value === ";")) {
          consume();
        }
      }

      if (!hasNamed) return arrayItems;
      if (!hasArray) return objectEntries;
      return Object.assign(arrayItems, objectEntries);
    }

    const value = parseTable();
    return { value, nextPos: pos };
  }

  function parseLuaTechTree(source) {
    if (typeof source !== "string" || !source.trim()) {
      throw new Error("Lua 파일 내용이 비어 있습니다.");
    }
    const tokens = tokenizeLua(source);
    const sections = {};

    for (let i = 0; i + 4 < tokens.length; i += 1) {
      const t0 = tokens[i];
      const t1 = tokens[i + 1];
      const t2 = tokens[i + 2];
      const t3 = tokens[i + 3];
      const t4 = tokens[i + 4];
      if (
        t0.type === "ident" &&
        t1.type === "punct" &&
        t1.value === "." &&
        t2.type === "ident" &&
        (t2.value === "chassis" || t2.value === "nodes" || t2.value === "edges") &&
        t3.type === "punct" &&
        t3.value === "=" &&
        t4.type === "punct" &&
        t4.value === "{"
      ) {
        const parsed = parseLuaTableLiteral(tokens, i + 4);
        sections[t2.value] = parsed.value;
        i = parsed.nextPos - 1;
      }
    }

    if (!Array.isArray(sections.nodes) || !Array.isArray(sections.edges)) {
      throw new Error("TechTreeData.nodes 또는 TechTreeData.edges 테이블을 찾을 수 없습니다.");
    }

    const chassis = Array.isArray(sections.chassis) && sections.chassis.length > 0
      ? sections.chassis.map((ch, idx) => ({
          id: String(ch?.id || `chassis_${idx + 1}`),
          code: String(ch?.code || ""),
          name: String(ch?.name || ch?.id || `섀시 ${idx + 1}`),
          color: String(ch?.color || "#45e6ff"),
        }))
      : deepClone(DEFAULT_CHASSIS);

    const nodes = sections.nodes.map((n, idx) => {
      const tier = String(n?.tier || "small");
      const mods = Array.isArray(n?.modifiers)
        ? n.modifiers.map((m) => ({
            stat: String(m?.stat || ""),
            op: String(m?.op || "add"),
            value: m?.value ?? "",
          }))
        : [];
      return {
        id: String(n?.id || `node_${idx + 1}`),
        name: String(n?.name || ""),
        tier,
        chassisId: tier === "start" ? (n?.chassisId ? String(n.chassisId) : null) : null,
        branch: String(n?.branch || "neutral"),
        cost: Number(n?.cost) || 0,
        x: Math.round(Number(n?.x) || 0) || 0,
        y: Math.round(Number(n?.y) || 0) || 0,
        icon: String(n?.icon || ""),
        description: String(n?.description || ""),
        customEffect: String(n?.customEffect || ""),
        modifiers: mods,
      };
    });

    const edges = sections.edges
      .filter((e) => e && e.from && e.to)
      .map((e) => ({
        from: String(e.from),
        to: String(e.to),
      }));

    return {
      version: 1,
      chassis,
      nodes,
      edges,
    };
  }

  function migrateLegacyChassis(project) {
    if (!project || !Array.isArray(project.chassis) || !Array.isArray(project.nodes)) {
      return false;
    }

    const LEGACY_IDS = new Set(["mystery_1", "chassis_3", "chassis_4", "chassis_5", "chassis_6"]);
    const START_ID_MAP = {
      start_striker: "striker",
      start_vanguard: "vanguard",
      start_destroyer: "destroyer",
      start_juggernaut: "juggernaut",
      start_hive: "hive",
      start_egis: "aegis",
      start_aegis: "aegis",
      start_reaper: "reaper",
      start_specter: "specter",
    };
    const START_NAME_MAP = {
      스트라이커: "striker",
      "스트라이커 MK-I": "striker",
      "스트라이커 스타팅": "striker",
      뱅가드: "vanguard",
      디스트로이어: "destroyer",
      저거넛: "juggernaut",
      하이브: "hive",
      이지스: "aegis",
      리퍼: "reaper",
      스펙터: "specter",
    };

    const hasLegacyChassis = project.chassis.some((c) => LEGACY_IDS.has(c.id));
    const hasLegacyStart = project.nodes.some(
      (n) =>
        n.tier === "start" &&
        (n.id === "start_egis" ||
          ((n.id === "start_destroyer" || n.id === "start_reaper") && n.chassisId === "striker") ||
          LEGACY_IDS.has(n.chassisId))
    );

    if (!hasLegacyChassis && !hasLegacyStart) {
      return false;
    }

    let changed = false;

    if (hasLegacyChassis) {
      const defaultIds = new Set(DEFAULT_CHASSIS.map((c) => c.id));
      const customChassis = project.chassis.filter((c) => !LEGACY_IDS.has(c.id) && !defaultIds.has(c.id));
      project.chassis = deepClone(DEFAULT_CHASSIS).concat(deepClone(customChassis));
      changed = true;
    }

    const hasStartAegis = project.nodes.some((n) => n.id === "start_aegis");
    for (const n of project.nodes) {
      if (n.id === "start_egis" && !hasStartAegis) {
        n.id = "start_aegis";
        for (const e of project.edges || []) {
          if (e.from === "start_egis") e.from = "start_aegis";
          if (e.to === "start_egis") e.to = "start_aegis";
        }
        changed = true;
      }

      if (n.tier === "start") {
        const canonical = START_ID_MAP[n.id] || START_NAME_MAP[String(n.name || "").trim()];
        if (canonical && n.chassisId !== canonical) {
          n.chassisId = canonical;
          changed = true;
        }
      }
    }

    return changed;
  }

  const core = {
    DEFAULT_CHASSIS,
    createDefaultProject,
    generateLuaExport,
    parseLuaTechTree,
    migrateLegacyChassis,
    validateTreeData,
  };

  if (typeof globalThis !== "undefined") {
    globalThis.TechTreeEditorCore = core;
  }
  if (typeof module !== "undefined" && module.exports) {
    module.exports = core;
  }
  if (typeof document === "undefined") {
    return;
  }

  // Application State
  const state = {
    project: createDefaultProject(),
    mode: "edit", // "edit" | "sim"
    tool: "select", // "select" | "connect" | "add_small" | "add_medium" | "add_large" | "add_start"
    snapGrid: true,
    showRadial: true,
    chassisFilter: null, // null = all, or chassisId
    camera: { x: 0, y: 0, zoom: 1.0 },
    selectedNodeIds: new Set(),
    selectedEdgeKey: null,
    hoverNodeId: null,
    hoverEdgeKey: null,
    connectOriginId: null,
    dragConnect: null, // { fromId, x, y }
    marquee: null, // { x0, y0, x1, y1 }
    draggingNodes: null, // { startWorldX, startWorldY, origPositions: Map, moved: false }
    panning: null, // { startScreenX, startScreenY, origCamX, origCamY }
    spaceDown: false,
    cursorWorld: { x: 0, y: 0 },
    history: [],
    historyIndex: -1,
    editingChassisId: null,
    sim: {
      chassisId: "striker",
      budget: 25,
      allocated: new Set(),
    },
  };

  // DOM References
  const el = {
    canvas: document.getElementById("treeCanvas"),
    minimap: document.getElementById("minimapCanvas"),
    btnModeEdit: document.getElementById("btnModeEdit"),
    btnModeSim: document.getElementById("btnModeSim"),
    btnUndo: document.getElementById("btnUndo"),
    btnRedo: document.getElementById("btnRedo"),
    btnToggleGrid: document.getElementById("btnToggleGrid"),
    btnToggleRadial: document.getElementById("btnToggleRadial"),
    btnFitView: document.getElementById("btnFitView"),
    btnResetEight: document.getElementById("btnResetEight"),
    btnImportLua: document.getElementById("btnImportLua"),
    fileImportLua: document.getElementById("fileImportLua"),
    btnImportJson: document.getElementById("btnImportJson"),
    fileImportJson: document.getElementById("fileImportJson"),
    btnExportJson: document.getElementById("btnExportJson"),
    btnExportLua: document.getElementById("btnExportLua"),
    editToolsBlock: document.getElementById("editToolsBlock"),
    simControlsBlock: document.getElementById("simControlsBlock"),
    toolBtns: Array.from(document.querySelectorAll(".tool-btn")),
    btnDuplicate: document.getElementById("btnDuplicate"),
    btnRotate45: document.getElementById("btnRotate45"),
    btnDeleteSelected: document.getElementById("btnDeleteSelected"),
    simChassisSelect: document.getElementById("simChassisSelect"),
    simBudgetInput: document.getElementById("simBudgetInput"),
    simSpent: document.getElementById("simSpent"),
    simBudgetLabel: document.getElementById("simBudgetLabel"),
    simCount: document.getElementById("simCount"),
    btnSimReset: document.getElementById("btnSimReset"),
    simStatsList: document.getElementById("simStatsList"),
    btnAddChassis: document.getElementById("btnAddChassis"),
    btnShowAllChassis: document.getElementById("btnShowAllChassis"),
    chassisList: document.getElementById("chassisList"),
    validationCount: document.getElementById("validationCount"),
    treeStatsBadge: document.getElementById("treeStatsBadge"),
    validationList: document.getElementById("validationList"),
    statusHint: document.getElementById("statusHint"),
    zoomReadout: document.getElementById("zoomReadout"),
    cursorCoord: document.getElementById("cursorCoord"),
    inspectorEmpty: document.getElementById("inspectorEmpty"),
    inspectorMulti: document.getElementById("inspectorMulti"),
    multiCount: document.getElementById("multiCount"),
    multiBranchSelect: document.getElementById("multiBranchSelect"),
    btnApplyMultiBranch: document.getElementById("btnApplyMultiBranch"),
    multiCostInput: document.getElementById("multiCostInput"),
    btnApplyMultiCost: document.getElementById("btnApplyMultiCost"),
    btnConnectChain: document.getElementById("btnConnectChain"),
    btnAlignGrid: document.getElementById("btnAlignGrid"),
    inspectorEdge: document.getElementById("inspectorEdge"),
    edgeInfoText: document.getElementById("edgeInfoText"),
    btnDeleteEdge: document.getElementById("btnDeleteEdge"),
    inspectorNode: document.getElementById("inspectorNode"),
    nodeTierBadge: document.getElementById("nodeTierBadge"),
    inpId: document.getElementById("inpId"),
    inpName: document.getElementById("inpName"),
    inpTier: document.getElementById("inpTier"),
    inpCost: document.getElementById("inpCost"),
    fieldChassisWrap: document.getElementById("fieldChassisWrap"),
    inpChassis: document.getElementById("inpChassis"),
    inpBranch: document.getElementById("inpBranch"),
    inpIcon: document.getElementById("inpIcon"),
    inpX: document.getElementById("inpX"),
    inpY: document.getElementById("inpY"),
    inpDesc: document.getElementById("inpDesc"),
    btnAddMod: document.getElementById("btnAddMod"),
    modifiersContainer: document.getElementById("modifiersContainer"),
    statKeysDatalist: document.getElementById("statKeysDatalist"),
    inpCustom: document.getElementById("inpCustom"),
    neighborCount: document.getElementById("neighborCount"),
    neighborList: document.getElementById("neighborList"),
    luaModal: document.getElementById("luaModal"),
    btnCloseLuaModal: document.getElementById("btnCloseLuaModal"),
    luaOutputArea: document.getElementById("luaOutputArea"),
    luaCopyStatus: document.getElementById("luaCopyStatus"),
    btnCopyLua: document.getElementById("btnCopyLua"),
    btnDownloadLua: document.getElementById("btnDownloadLua"),
    chassisModal: document.getElementById("chassisModal"),
    chassisModalTitle: document.getElementById("chassisModalTitle"),
    btnCloseChassisModal: document.getElementById("btnCloseChassisModal"),
    newChassisId: document.getElementById("newChassisId"),
    newChassisCode: document.getElementById("newChassisCode"),
    newChassisName: document.getElementById("newChassisName"),
    newChassisColor: document.getElementById("newChassisColor"),
    btnCancelChassis: document.getElementById("btnCancelChassis"),
    btnConfirmChassis: document.getElementById("btnConfirmChassis"),
  };

  const ctx = el.canvas.getContext("2d");
  const miniCtx = el.minimap.getContext("2d");

  // Helpers
  function getNode(id) {
    return state.project.nodes.find((n) => n.id === id) || null;
  }

  function getChassis(id) {
    return state.project.chassis.find((c) => c.id === id) || null;
  }

  function getBranchColor(branchId) {
    const b = BRANCHES.find((item) => item.id === branchId);
    return b ? b.color : "#8ea2c6";
  }

  function getNodeColor(node) {
    if (node.tier === "start" && node.chassisId) {
      const ch = getChassis(node.chassisId);
      if (ch && ch.color) return ch.color;
    }
    return getBranchColor(node.branch);
  }

  function snap(val) {
    const res = state.snapGrid ? Math.round(val / GRID_STEP) * GRID_STEP : Math.round(val);
    return res === 0 ? 0 : res;
  }

  function generateUniqueId(prefix) {
    const existing = new Set(state.project.nodes.map((n) => n.id));
    let idx = 1;
    while (existing.has(`${prefix}_${idx}`)) {
      idx += 1;
    }
    return `${prefix}_${idx}`;
  }

  function buildAdjacency() {
    return buildAdjacencyFromProject(state.project);
  }

  // Persistence & History
  function saveToStorage() {
    try {
      localStorage.setItem(STORAGE_KEY, JSON.stringify(state.project));
    } catch (_) {
      // Ignore storage quota errors
    }
  }

  function loadFromStorage() {
    try {
      const raw = localStorage.getItem(STORAGE_KEY);
      if (!raw) return false;
      const parsed = JSON.parse(raw);
      if (parsed && Array.isArray(parsed.nodes) && Array.isArray(parsed.edges) && Array.isArray(parsed.chassis)) {
        const migrated = migrateLegacyChassis(parsed);
        state.project = parsed;
        if (migrated) {
          saveToStorage();
        }
        return true;
      }
    } catch (_) {
      // Fall back to default
    }
    return false;
  }

  function pushHistory() {
    const snapshot = deepClone(state.project);
    if (state.historyIndex < state.history.length - 1) {
      state.history = state.history.slice(0, state.historyIndex + 1);
    }
    state.history.push(snapshot);
    if (state.history.length > MAX_HISTORY) {
      state.history.shift();
    }
    state.historyIndex = state.history.length - 1;
    saveToStorage();
    updateHistoryButtons();
  }

  function updateHistoryButtons() {
    el.btnUndo.disabled = state.historyIndex <= 0;
    el.btnRedo.disabled = state.historyIndex >= state.history.length - 1;
  }

  function undo() {
    if (state.historyIndex <= 0) return;
    state.historyIndex -= 1;
    state.project = deepClone(state.history[state.historyIndex]);
    state.selectedNodeIds.clear();
    state.selectedEdgeKey = null;
    saveToStorage();
    refreshAllUI();
  }

  function redo() {
    if (state.historyIndex >= state.history.length - 1) return;
    state.historyIndex += 1;
    state.project = deepClone(state.history[state.historyIndex]);
    state.selectedNodeIds.clear();
    state.selectedEdgeKey = null;
    saveToStorage();
    refreshAllUI();
  }

  // Coordinate Conversion
  function screenToWorld(sx, sy) {
    const rect = el.canvas.getBoundingClientRect();
    const cx = rect.width / 2;
    const cy = rect.height / 2;
    return {
      x: (sx - cx) / state.camera.zoom + state.camera.x,
      y: (sy - cy) / state.camera.zoom + state.camera.y,
    };
  }

  function worldToScreen(wx, wy) {
    const rect = el.canvas.getBoundingClientRect();
    const cx = rect.width / 2;
    const cy = rect.height / 2;
    return {
      x: (wx - state.camera.x) * state.camera.zoom + cx,
      y: (wy - state.camera.y) * state.camera.zoom + cy,
    };
  }

  function hitTestNode(wx, wy) {
    for (let i = state.project.nodes.length - 1; i >= 0; i -= 1) {
      const n = state.project.nodes[i];
      const r = (TIER_META[n.tier]?.radius || 16) + 5;
      const dx = wx - n.x;
      const dy = wy - n.y;
      if (dx * dx + dy * dy <= r * r) {
        return n;
      }
    }
    return null;
  }

  function pointToSegmentDist(px, py, x1, y1, x2, y2) {
    const dx = x2 - x1;
    const dy = y2 - y1;
    const lenSq = dx * dx + dy * dy;
    if (lenSq === 0) return Math.hypot(px - x1, py - y1);
    const t = Math.max(0, Math.min(1, ((px - x1) * dx + (py - y1) * dy) / lenSq));
    return Math.hypot(px - (x1 + t * dx), py - (y1 + t * dy));
  }

  function hitTestEdge(wx, wy) {
    const threshold = 7 / state.camera.zoom;
    for (const e of state.project.edges) {
      const a = getNode(e.from);
      const b = getNode(e.to);
      if (!a || !b) continue;
      if (pointToSegmentDist(wx, wy, a.x, a.y, b.x, b.y) <= threshold) {
        return edgeKey(e.from, e.to);
      }
    }
    return null;
  }

  // Graph Mutations
  function addNode(tier, wx, wy) {
    const meta = TIER_META[tier] || TIER_META.small;
    const defaultChassis = state.chassisFilter || (state.project.chassis[0]?.id || "striker");
    const prefix = tier === "start" ? `start_${defaultChassis}` : `${tier}_node`;
    const id = generateUniqueId(prefix);
    const defaultNames = {
      start: "신규 스타팅",
      small: "소형 노드",
      medium: "중형 노터블",
      large: "대형 키스톤",
    };

    const node = {
      id,
      name: defaultNames[tier] || "노드",
      tier,
      chassisId: tier === "start" ? defaultChassis : null,
      branch: "neutral",
      cost: meta.defaultCost,
      x: snap(wx),
      y: snap(wy),
      icon: "",
      description: "",
      customEffect: "",
      modifiers: [],
    };

    state.project.nodes.push(node);
    state.selectedNodeIds = new Set([node.id]);
    state.selectedEdgeKey = null;
    pushHistory();
    refreshAllUI();
    return node;
  }

  function toggleEdge(idA, idB) {
    if (!idA || !idB || idA === idB) return false;
    const key = edgeKey(idA, idB);
    const idx = state.project.edges.findIndex((e) => edgeKey(e.from, e.to) === key);
    if (idx >= 0) {
      state.project.edges.splice(idx, 1);
    } else {
      state.project.edges.push({ from: idA, to: idB });
    }
    pushHistory();
    refreshAllUI();
    return true;
  }

  function deleteSelection() {
    if (state.selectedEdgeKey) {
      state.project.edges = state.project.edges.filter((e) => edgeKey(e.from, e.to) !== state.selectedEdgeKey);
      state.selectedEdgeKey = null;
      pushHistory();
      refreshAllUI();
      return;
    }
    if (state.selectedNodeIds.size === 0) return;
    const delSet = new Set(state.selectedNodeIds);
    state.project.nodes = state.project.nodes.filter((n) => !delSet.has(n.id));
    state.project.edges = state.project.edges.filter((e) => !delSet.has(e.from) && !delSet.has(e.to));
    state.selectedNodeIds.clear();
    pushHistory();
    refreshAllUI();
  }

  function duplicateSelection(rotateDeg = 0) {
    if (state.selectedNodeIds.size === 0) return;
    const selected = state.project.nodes.filter((n) => state.selectedNodeIds.has(n.id));
    const idMap = new Map();
    const rad = (rotateDeg * Math.PI) / 180;
    const cos = Math.cos(rad);
    const sin = Math.sin(rad);

    const newIds = new Set();
    for (const orig of selected) {
      const copy = deepClone(orig);
      copy.id = generateUniqueId(orig.tier === "start" ? "start_copy" : `${orig.tier}_node`);
      if (rotateDeg !== 0) {
        copy.x = snap(orig.x * cos - orig.y * sin);
        copy.y = snap(orig.x * sin + orig.y * cos);
      } else {
        copy.x = snap(orig.x + 40);
        copy.y = snap(orig.y + 40);
      }
      state.project.nodes.push(copy);
      idMap.set(orig.id, copy.id);
      newIds.add(copy.id);
    }

    for (const e of [...state.project.edges]) {
      if (idMap.has(e.from) && idMap.has(e.to)) {
        state.project.edges.push({ from: idMap.get(e.from), to: idMap.get(e.to) });
      }
    }

    state.selectedNodeIds = newIds;
    state.selectedEdgeKey = null;
    pushHistory();
    refreshAllUI();
  }

  // Simulation Logic
  function resetSimulation() {
    state.sim.allocated.clear();
    const starts = state.project.nodes.filter(
      (n) => n.tier === "start" && (state.sim.chassisId === "__all__" || n.chassisId === state.sim.chassisId)
    );
    for (const s of starts) {
      state.sim.allocated.add(s.id);
    }
    renderSimPanel();
  }

  function getSimSpent() {
    let total = 0;
    for (const id of state.sim.allocated) {
      const n = getNode(id);
      if (n && n.tier !== "start") {
        total += Number(n.cost) || 0;
      }
    }
    return total;
  }

  function canAllocateInSim(nodeId) {
    const node = getNode(nodeId);
    if (!node || state.sim.allocated.has(nodeId)) return false;
    if (node.tier === "start") {
      return state.sim.chassisId === "__all__" || node.chassisId === state.sim.chassisId;
    }
    const cost = Number(node.cost) || 0;
    if (getSimSpent() + cost > state.sim.budget) return false;
    const adj = buildAdjacency();
    const neighbors = adj.get(nodeId) || [];
    return neighbors.some((nb) => state.sim.allocated.has(nb));
  }

  function canDeallocateInSim(nodeId) {
    const node = getNode(nodeId);
    if (!node || !state.sim.allocated.has(nodeId)) return false;
    if (node.tier === "start") return false;

    const remaining = new Set(state.sim.allocated);
    remaining.delete(nodeId);

    const activeStarts = [...remaining].filter((id) => {
      const n = getNode(id);
      return n && n.tier === "start";
    });
    if (activeStarts.length === 0) return remaining.size === 0;

    const adj = buildAdjacency();
    const visited = new Set(activeStarts);
    const queue = [...activeStarts];
    while (queue.length > 0) {
      const cur = queue.shift();
      for (const nb of adj.get(cur) || []) {
        if (remaining.has(nb) && !visited.has(nb)) {
          visited.add(nb);
          queue.push(nb);
        }
      }
    }
    return visited.size === remaining.size;
  }

  function toggleSimNode(nodeId) {
    if (state.sim.allocated.has(nodeId)) {
      if (canDeallocateInSim(nodeId)) {
        state.sim.allocated.delete(nodeId);
        renderSimPanel();
      }
    } else if (canAllocateInSim(nodeId)) {
      state.sim.allocated.add(nodeId);
      renderSimPanel();
    }
  }

  function renderSimPanel() {
    const spent = getSimSpent();
    el.simSpent.textContent = String(spent);
    el.simBudgetLabel.textContent = String(state.sim.budget);
    el.simCount.textContent = String(state.sim.allocated.size);

    const statTotals = new Map();
    const customNotes = [];
    for (const id of state.sim.allocated) {
      const n = getNode(id);
      if (!n) continue;
      for (const m of n.modifiers || []) {
        const statName = String(m.stat || "").trim();
        if (!statName || m.value === "" || m.value === null || m.value === undefined) continue;
        const k = `${statName} (${m.op || "add"})`;
        const prev = statTotals.get(k) || 0;
        const val = Number(m.value);
        if (!Number.isNaN(val)) {
          statTotals.set(k, prev + val);
        }
      }
      if (n.customEffect && n.customEffect.trim()) {
        customNotes.push(`${n.name}: ${n.customEffect.trim()}`);
      }
    }

    el.simStatsList.innerHTML = "";
    if (statTotals.size === 0 && customNotes.length === 0) {
      const li = document.createElement("li");
      li.textContent = "활성화된 스탯 수정치가 없습니다.";
      li.style.color = "#8ea2c6";
      el.simStatsList.appendChild(li);
      return;
    }

    for (const [k, v] of statTotals.entries()) {
      const li = document.createElement("li");
      const rounded = Math.round(v * 1000) / 1000;
      li.innerHTML = `<span>${k}</span><strong>${rounded >= 0 ? "+" : ""}${rounded}</strong>`;
      el.simStatsList.appendChild(li);
    }
    for (const note of customNotes) {
      const li = document.createElement("li");
      li.style.color = "#ffcf54";
      li.textContent = `★ ${note}`;
      el.simStatsList.appendChild(li);
    }
  }

  // Validation
  function validateTree() {
    return validateTreeData(state.project);
  }

  function renderValidation() {
    const issues = validateTree();
    el.validationCount.textContent = String(issues.length);
    el.treeStatsBadge.textContent = `노드 ${state.project.nodes.length} · 선 ${state.project.edges.length}`;
    el.validationList.innerHTML = "";

    if (issues.length === 0) {
      const li = document.createElement("li");
      li.className = "val-item ok";
      li.textContent = "모든 노드 ID와 연결 상태가 정상입니다.";
      el.validationList.appendChild(li);
      return;
    }

    for (const issue of issues) {
      const li = document.createElement("li");
      li.className = `val-item ${issue.level}`;
      li.textContent = issue.text;
      if (issue.nodeId) {
        li.addEventListener("click", () => {
          const target = getNode(issue.nodeId);
          if (!target) return;
          state.camera.x = target.x;
          state.camera.y = target.y;
          state.selectedNodeIds = new Set([target.id]);
          state.selectedEdgeKey = null;
          renderInspector();
        });
      }
      el.validationList.appendChild(li);
    }
  }

  // Chassis List & Dropdowns
  function openChassisModal(existingChassis = null) {
    if (existingChassis) {
      state.editingChassisId = existingChassis.id;
      el.chassisModalTitle.textContent = "섀시 편집";
      el.btnConfirmChassis.textContent = "저장";
      el.newChassisId.value = existingChassis.id;
      el.newChassisCode.value = existingChassis.code || "";
      el.newChassisName.value = existingChassis.name || "";
      el.newChassisColor.value = existingChassis.color || "#45e6ff";
    } else {
      state.editingChassisId = null;
      el.chassisModalTitle.textContent = "새 섀시 등록";
      el.btnConfirmChassis.textContent = "등록";
      el.newChassisId.value = "";
      el.newChassisCode.value = "";
      el.newChassisName.value = "";
      el.newChassisColor.value = "#45e6ff";
    }
    el.chassisModal.classList.remove("hidden");
    el.newChassisId.focus();
  }

  function deleteChassis(chassisId) {
    if (state.project.chassis.length <= 1) {
      alert("최소 1개 이상의 섀시가 필요합니다.");
      return;
    }
    const ch = getChassis(chassisId);
    if (!ch) return;
    const affectedStarts = state.project.nodes.filter((n) => n.tier === "start" && n.chassisId === chassisId);
    const msg =
      affectedStarts.length > 0
        ? `'${ch.name}' (${ch.id}) 섀시를 삭제할까요?\n연결된 스타팅 노드 ${affectedStarts.length}개의 소속 섀시가 미지정 상태가 됩니다.`
        : `'${ch.name}' (${ch.id}) 섀시를 삭제할까요?`;
    if (!confirm(msg)) return;

    state.project.chassis = state.project.chassis.filter((c) => c.id !== chassisId);
    for (const n of affectedStarts) {
      n.chassisId = null;
    }
    if (state.chassisFilter === chassisId) {
      state.chassisFilter = null;
    }
    if (state.sim.chassisId === chassisId) {
      state.sim.chassisId = state.project.chassis[0]?.id || "__all__";
    }
    pushHistory();
    refreshAllUI();
  }

  function renderChassisUI() {
    el.chassisList.innerHTML = "";
    el.btnShowAllChassis.classList.toggle("active", state.chassisFilter === null);

    for (const ch of state.project.chassis) {
      const startCount = state.project.nodes.filter((n) => n.tier === "start" && n.chassisId === ch.id).length;
      const li = document.createElement("li");
      li.className = `chassis-item ${state.chassisFilter === ch.id ? "active" : ""}`;

      const left = document.createElement("div");
      left.className = "chassis-left";
      const swatch = document.createElement("span");
      swatch.className = "chassis-swatch";
      swatch.style.background = ch.color || "#45e6ff";
      const nameSpan = document.createElement("span");
      nameSpan.className = "chassis-name";
      nameSpan.title = ch.id;
      nameSpan.textContent = `${ch.code} ${ch.name}`;
      left.append(swatch, nameSpan);

      const right = document.createElement("div");
      right.className = "chassis-right";

      const countSpan = document.createElement("span");
      countSpan.className = "chassis-count";
      countSpan.textContent = `★${startCount}`;

      const editBtn = document.createElement("button");
      editBtn.type = "button";
      editBtn.className = "chassis-act-btn";
      editBtn.title = "섀시 편집";
      editBtn.setAttribute("aria-label", `${ch.name} 편집`);
      editBtn.textContent = "✎";
      editBtn.addEventListener("click", (ev) => {
        ev.stopPropagation();
        openChassisModal(ch);
      });

      const delBtn = document.createElement("button");
      delBtn.type = "button";
      delBtn.className = "chassis-act-btn danger";
      delBtn.title = "섀시 삭제";
      delBtn.setAttribute("aria-label", `${ch.name} 삭제`);
      delBtn.textContent = "✕";
      delBtn.addEventListener("click", (ev) => {
        ev.stopPropagation();
        deleteChassis(ch.id);
      });

      right.append(countSpan, editBtn, delBtn);
      li.append(left, right);
      li.addEventListener("click", () => {
        state.chassisFilter = state.chassisFilter === ch.id ? null : ch.id;
        renderChassisUI();
      });
      el.chassisList.appendChild(li);
    }

    // Update Inspector chassis dropdown
    const prevVal = el.inpChassis.value;
    el.inpChassis.innerHTML = "";
    for (const ch of state.project.chassis) {
      const opt = document.createElement("option");
      opt.value = ch.id;
      opt.textContent = `${ch.code} — ${ch.name} (${ch.id})`;
      el.inpChassis.appendChild(opt);
    }
    if (prevVal && state.project.chassis.some((c) => c.id === prevVal)) {
      el.inpChassis.value = prevVal;
    }

    // Update Sim chassis dropdown
    const prevSim = state.sim.chassisId;
    el.simChassisSelect.innerHTML = "";
    const allOpt = document.createElement("option");
    allOpt.value = "__all__";
    allOpt.textContent = "전체 섀시 스타팅 동시 활성";
    el.simChassisSelect.appendChild(allOpt);
    for (const ch of state.project.chassis) {
      const opt = document.createElement("option");
      opt.value = ch.id;
      opt.textContent = `${ch.code} — ${ch.name}`;
      el.simChassisSelect.appendChild(opt);
    }
    const validSim =
      prevSim === "__all__" || state.project.chassis.some((c) => c.id === prevSim)
        ? prevSim
        : state.project.chassis[0]?.id || "__all__";
    state.sim.chassisId = validSim;
    el.simChassisSelect.value = validSim;
  }

  function populateBranchDropdowns() {
    for (const select of [el.inpBranch, el.multiBranchSelect]) {
      select.innerHTML = "";
      for (const b of BRANCHES) {
        const opt = document.createElement("option");
        opt.value = b.id;
        opt.textContent = b.name;
        select.appendChild(opt);
      }
    }
  }

  function populateStatDatalist() {
    el.statKeysDatalist.innerHTML = "";
    for (const s of STAT_KEYS) {
      if (s.key === "custom") continue;
      const opt = document.createElement("option");
      opt.value = s.key;
      opt.textContent = s.label;
      el.statKeysDatalist.appendChild(opt);
    }
  }

  function parseModifierValue(raw) {
    const trimmed = String(raw ?? "").trim();
    if (trimmed === "") return "";
    const num = Number(trimmed);
    return !Number.isNaN(num) ? num : trimmed;
  }

  // Right Inspector
  function renderInspector() {
    el.inspectorEmpty.classList.add("hidden");
    el.inspectorMulti.classList.add("hidden");
    el.inspectorEdge.classList.add("hidden");
    el.inspectorNode.classList.add("hidden");

    if (state.selectedEdgeKey) {
      const e = state.project.edges.find((item) => edgeKey(item.from, item.to) === state.selectedEdgeKey);
      if (e) {
        const a = getNode(e.from);
        const b = getNode(e.to);
        el.edgeInfoText.textContent = `${a ? a.name : e.from} (${e.from})  ↔  ${b ? b.name : e.to} (${e.to})`;
        el.inspectorEdge.classList.remove("hidden");
        return;
      }
    }

    if (state.selectedNodeIds.size === 0) {
      el.inspectorEmpty.classList.remove("hidden");
      return;
    }

    if (state.selectedNodeIds.size > 1) {
      el.multiCount.textContent = String(state.selectedNodeIds.size);
      el.inspectorMulti.classList.remove("hidden");
      return;
    }

    const nodeId = [...state.selectedNodeIds][0];
    const node = getNode(nodeId);
    if (!node) {
      el.inspectorEmpty.classList.remove("hidden");
      return;
    }

    el.inspectorNode.classList.remove("hidden");
    el.nodeTierBadge.textContent = (TIER_META[node.tier]?.label || node.tier).toUpperCase();
    el.nodeTierBadge.style.borderColor = getNodeColor(node);
    el.nodeTierBadge.style.color = getNodeColor(node);

    el.inpId.value = node.id;
    el.inpName.value = node.name || "";
    el.inpTier.value = node.tier || "small";
    el.inpCost.value = node.cost ?? 1;
    el.inpBranch.value = node.branch || "neutral";
    el.inpIcon.value = node.icon || "";
    el.inpX.value = Math.round(node.x);
    el.inpY.value = Math.round(node.y);
    el.inpDesc.value = node.description || "";
    el.inpCustom.value = node.customEffect || "";

    if (node.tier === "start") {
      el.fieldChassisWrap.classList.remove("hidden");
      el.inpChassis.value = node.chassisId || (state.project.chassis[0]?.id || "striker");
    } else {
      el.fieldChassisWrap.classList.add("hidden");
    }

    renderModifiersEditor(node);
    renderNeighborsEditor(node);
  }

  function renderModifiersEditor(node, focusIndex = -1) {
    el.modifiersContainer.innerHTML = "";
    const mods = node.modifiers || [];
    if (mods.length === 0) {
      const emptyMsg = document.createElement("p");
      emptyMsg.className = "mod-empty";
      emptyMsg.textContent = "등록된 스탯 수정치가 없습니다. '+ 스탯 추가'로 항목과 수치를 입력하세요.";
      el.modifiersContainer.appendChild(emptyMsg);
      return;
    }

    mods.forEach((mod, idx) => {
      const row = document.createElement("div");
      row.className = "mod-row";

      const topRow = document.createElement("div");
      topRow.className = "mod-row-top";

      const statInp = document.createElement("input");
      statInp.type = "text";
      statInp.className = "mod-stat-input";
      statInp.placeholder = "항목 (예: maxShield 또는 직접 입력)";
      statInp.setAttribute("list", "statKeysDatalist");
      statInp.value = mod.stat ?? "";
      statInp.addEventListener("input", () => {
        mod.stat = statInp.value;
        saveToStorage();
        if (state.mode === "sim") renderSimPanel();
      });
      statInp.addEventListener("change", () => {
        mod.stat = statInp.value.trim();
        statInp.value = mod.stat;
        pushHistory();
        if (state.mode === "sim") renderSimPanel();
      });

      const delBtn = document.createElement("button");
      delBtn.type = "button";
      delBtn.className = "mod-del";
      delBtn.textContent = "✕";
      delBtn.title = "항목 제거";
      delBtn.setAttribute("aria-label", "항목 제거");
      delBtn.addEventListener("click", () => {
        node.modifiers.splice(idx, 1);
        pushHistory();
        renderModifiersEditor(node);
        if (state.mode === "sim") renderSimPanel();
      });

      topRow.append(statInp, delBtn);

      const bottomRow = document.createElement("div");
      bottomRow.className = "mod-row-bottom";

      const opSel = document.createElement("select");
      opSel.className = "mod-op-select";
      for (const op of [
        { v: "add", l: "+가산" },
        { v: "mult", l: "%배율" },
        { v: "set", l: "=고정" },
        { v: "flag", l: "해금" },
      ]) {
        const opt = document.createElement("option");
        opt.value = op.v;
        opt.textContent = op.l;
        opSel.appendChild(opt);
      }
      opSel.value = mod.op || "add";
      opSel.addEventListener("change", () => {
        mod.op = opSel.value;
        pushHistory();
        if (state.mode === "sim") renderSimPanel();
      });

      const valInp = document.createElement("input");
      valInp.type = "text";
      valInp.className = "mod-val-input";
      valInp.placeholder = "수치 (예: 10, 0.15)";
      valInp.value = mod.value ?? "";
      valInp.addEventListener("input", () => {
        mod.value = parseModifierValue(valInp.value);
        saveToStorage();
        if (state.mode === "sim") renderSimPanel();
      });
      valInp.addEventListener("change", () => {
        mod.value = parseModifierValue(valInp.value);
        pushHistory();
        if (state.mode === "sim") renderSimPanel();
      });

      bottomRow.append(opSel, valInp);
      row.append(topRow, bottomRow);
      el.modifiersContainer.appendChild(row);

      if (idx === focusIndex) {
        statInp.focus();
      }
    });
  }

  function renderNeighborsEditor(node) {
    const adj = buildAdjacency();
    const neighbors = adj.get(node.id) || [];
    el.neighborCount.textContent = String(neighbors.length);
    el.neighborList.innerHTML = "";

    for (const nbId of neighbors) {
      const nb = getNode(nbId);
      const li = document.createElement("li");
      li.className = "neighbor-item";
      const label = document.createElement("span");
      label.textContent = nb ? `${nb.name} (${nb.id})` : nbId;
      label.style.cursor = "pointer";
      label.addEventListener("click", () => {
        if (!nb) return;
        state.selectedNodeIds = new Set([nb.id]);
        state.selectedEdgeKey = null;
        renderInspector();
      });

      const unlinkBtn = document.createElement("button");
      unlinkBtn.textContent = "연결 해제";
      unlinkBtn.addEventListener("click", () => toggleEdge(node.id, nbId));

      li.append(label, unlinkBtn);
      el.neighborList.appendChild(li);
    }
  }

  function refreshAllUI() {
    renderChassisUI();
    renderValidation();
    renderInspector();
    if (state.mode === "sim") {
      renderSimPanel();
    }
    updateHistoryButtons();
  }

  function downloadFile(filename, content, mimeType) {
    const blob = new Blob([content], { type: mimeType });
    const url = URL.createObjectURL(blob);
    const a = document.createElement("a");
    a.href = url;
    a.download = filename;
    document.body.appendChild(a);
    a.click();
    document.body.removeChild(a);
    URL.revokeObjectURL(url);
  }

  // Camera Fit
  function fitView() {
    if (state.project.nodes.length === 0) {
      state.camera = { x: 0, y: 0, zoom: 1 };
      return;
    }
    let minX = Infinity;
    let maxX = -Infinity;
    let minY = Infinity;
    let maxY = -Infinity;
    for (const n of state.project.nodes) {
      if (n.x < minX) minX = n.x;
      if (n.x > maxX) maxX = n.x;
      if (n.y < minY) minY = n.y;
      if (n.y > maxY) maxY = n.y;
    }
    const rect = el.canvas.getBoundingClientRect();
    const spanX = Math.max(360, maxX - minX + 220);
    const spanY = Math.max(360, maxY - minY + 220);
    const zoom = Math.max(0.15, Math.min(1.3, Math.min(rect.width / spanX, rect.height / spanY)));
    state.camera.x = (minX + maxX) / 2;
    state.camera.y = (minY + maxY) / 2;
    state.camera.zoom = zoom;
    el.zoomReadout.textContent = `${Math.round(zoom * 100)}%`;
  }

  // Canvas Rendering
  function drawPolygon(context, x, y, r, sides, rotationRad = 0) {
    context.beginPath();
    for (let i = 0; i < sides; i += 1) {
      const a = rotationRad + (i * Math.PI * 2) / sides;
      const px = x + Math.cos(a) * r;
      const py = y + Math.sin(a) * r;
      if (i === 0) context.moveTo(px, py);
      else context.lineTo(px, py);
    }
    context.closePath();
  }

  function resizeCanvas() {
    const rect = el.canvas.parentElement.getBoundingClientRect();
    const dpr = window.devicePixelRatio || 1;
    el.canvas.width = Math.max(1, Math.floor(rect.width * dpr));
    el.canvas.height = Math.max(1, Math.floor(rect.height * dpr));
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
  }

  function render() {
    const rect = el.canvas.getBoundingClientRect();
    const w = rect.width;
    const h = rect.height;

    ctx.clearRect(0, 0, w, h);

    ctx.save();
    ctx.translate(w / 2, h / 2);
    ctx.scale(state.camera.zoom, state.camera.zoom);
    ctx.translate(-state.camera.x, -state.camera.y);

    // 1. Background Grid
    if (state.snapGrid) {
      const viewLeft = state.camera.x - w / (2 * state.camera.zoom);
      const viewRight = state.camera.x + w / (2 * state.camera.zoom);
      const viewTop = state.camera.y - h / (2 * state.camera.zoom);
      const viewBottom = state.camera.y + h / (2 * state.camera.zoom);
      const step = state.camera.zoom < 0.45 ? GRID_STEP * 4 : GRID_STEP * 2;
      const startX = Math.floor(viewLeft / step) * step;
      const startY = Math.floor(viewTop / step) * step;

      ctx.strokeStyle = "rgba(56, 86, 134, 0.14)";
      ctx.lineWidth = 1 / state.camera.zoom;
      ctx.beginPath();
      for (let x = startX; x <= viewRight; x += step) {
        ctx.moveTo(x, viewTop);
        ctx.lineTo(x, viewBottom);
      }
      for (let y = startY; y <= viewBottom; y += step) {
        ctx.moveTo(viewLeft, y);
        ctx.lineTo(viewRight, y);
      }
      ctx.stroke();
    }

    // 2. PoE Radial Guide Rings
    if (state.showRadial) {
      const maxRadius = RADIAL_RING_STEP * RADIAL_RING_COUNT;
      const showMinorRings = state.camera.zoom >= 0.45;
      const spokeStep = state.camera.zoom < 0.2 ? 2 : 1;
      const majorStep = state.camera.zoom < 0.1 ? RADIAL_MAJOR_EVERY * 2 : RADIAL_MAJOR_EVERY;
      ctx.save();

      // Minor rings and radial spokes
      ctx.strokeStyle = "rgba(69, 230, 255, 0.10)";
      ctx.lineWidth = 1 / state.camera.zoom;
      ctx.beginPath();
      if (showMinorRings) {
        for (let i = 1; i <= RADIAL_RING_COUNT; i += 1) {
          if (i % RADIAL_MAJOR_EVERY === 0) continue;
          const r = i * RADIAL_RING_STEP;
          ctx.moveTo(r, 0);
          ctx.arc(0, 0, r, 0, Math.PI * 2);
        }
      }
      for (let i = 0; i < RADIAL_SPOKE_COUNT; i += spokeStep) {
        const a = (i * RADIAL_SPOKE_STEP_DEG * Math.PI) / 180;
        ctx.moveTo(0, 0);
        ctx.lineTo(Math.cos(a) * maxRadius, Math.sin(a) * maxRadius);
      }
      ctx.stroke();

      // Major rings (every 5th concentric ring, or 10th when zoomed far out)
      ctx.strokeStyle = "rgba(69, 230, 255, 0.20)";
      ctx.lineWidth = 2.2 / state.camera.zoom;
      ctx.beginPath();
      for (let i = majorStep; i <= RADIAL_RING_COUNT; i += majorStep) {
        const r = i * RADIAL_RING_STEP;
        ctx.moveTo(r, 0);
        ctx.arc(0, 0, r, 0, Math.PI * 2);
      }
      ctx.stroke();

      // Origin crosshair
      ctx.strokeStyle = "rgba(255, 207, 84, 0.25)";
      ctx.lineWidth = 1 / state.camera.zoom;
      ctx.beginPath();
      ctx.moveTo(-14, 0);
      ctx.lineTo(14, 0);
      ctx.moveTo(0, -14);
      ctx.lineTo(0, 14);
      ctx.stroke();
      ctx.restore();
    }

    // 3. Edges
    for (const e of state.project.edges) {
      const a = getNode(e.from);
      const b = getNode(e.to);
      if (!a || !b) continue;
      const key = edgeKey(e.from, e.to);
      const isSelected = state.selectedEdgeKey === key;
      const isHover = state.hoverEdgeKey === key;
      const simActive =
        state.mode === "sim" && state.sim.allocated.has(a.id) && state.sim.allocated.has(b.id);

      ctx.beginPath();
      ctx.moveTo(a.x, a.y);
      ctx.lineTo(b.x, b.y);

      if (simActive) {
        ctx.strokeStyle = "#ffcf54";
        ctx.lineWidth = 3.6;
      } else if (isSelected) {
        ctx.strokeStyle = "#ff5c7c";
        ctx.lineWidth = 3.4;
      } else if (isHover) {
        ctx.strokeStyle = "#45e6ff";
        ctx.lineWidth = 2.8;
      } else {
        ctx.strokeStyle = "rgba(128, 162, 214, 0.42)";
        ctx.lineWidth = 2;
      }
      ctx.stroke();
    }

    // Active drag-connect or connect-mode line
    if (state.dragConnect) {
      const fromNode = getNode(state.dragConnect.fromId);
      if (fromNode) {
        ctx.save();
        ctx.setLineDash([6, 4]);
        ctx.strokeStyle = "#45e6ff";
        ctx.lineWidth = 2.2;
        ctx.beginPath();
        ctx.moveTo(fromNode.x, fromNode.y);
        ctx.lineTo(state.dragConnect.x, state.dragConnect.y);
        ctx.stroke();
        ctx.restore();
      }
    } else if (state.tool === "connect" && state.connectOriginId) {
      const fromNode = getNode(state.connectOriginId);
      if (fromNode) {
        ctx.save();
        ctx.setLineDash([6, 4]);
        ctx.strokeStyle = "#45e6ff";
        ctx.lineWidth = 2;
        ctx.beginPath();
        ctx.moveTo(fromNode.x, fromNode.y);
        ctx.lineTo(state.cursorWorld.x, state.cursorWorld.y);
        ctx.stroke();
        ctx.restore();
      }
    }

    // 4. Nodes
    for (const n of state.project.nodes) {
      const meta = TIER_META[n.tier] || TIER_META.small;
      const r = meta.radius;
      const color = getNodeColor(n);
      const isSelected = state.selectedNodeIds.has(n.id);
      const isHover = state.hoverNodeId === n.id;

      let alpha = 1.0;
      if (state.chassisFilter && n.tier === "start" && n.chassisId !== state.chassisFilter) {
        alpha = 0.28;
      }

      const simAllocated = state.mode === "sim" && state.sim.allocated.has(n.id);
      const simAvailable = state.mode === "sim" && !simAllocated && canAllocateInSim(n.id);

      ctx.save();
      ctx.globalAlpha = alpha;

      // Glow for large/start/selected/sim-allocated
      if (n.tier === "large" || n.tier === "start" || isSelected || simAllocated) {
        ctx.shadowColor = simAllocated ? "#ffcf54" : color;
        ctx.shadowBlur = isSelected || simAllocated ? 18 : 10;
      }

      // Outer ring for start / large / available
      if (n.tier === "start") {
        drawPolygon(ctx, n.x, n.y, r + 5, 6, -Math.PI / 2);
        ctx.strokeStyle = simAllocated ? "#ffcf54" : color;
        ctx.lineWidth = 1.5;
        ctx.stroke();
      } else if (n.tier === "large") {
        drawPolygon(ctx, n.x, n.y, r + 4, 8, Math.PI / 8);
        ctx.strokeStyle = simAllocated ? "#ffcf54" : color;
        ctx.lineWidth = 1.4;
        ctx.stroke();
      } else if (simAvailable) {
        ctx.beginPath();
        ctx.arc(n.x, n.y, r + 5, 0, Math.PI * 2);
        ctx.strokeStyle = "rgba(68, 245, 168, 0.7)";
        ctx.lineWidth = 2;
        ctx.stroke();
      }

      // Main Shape
      if (n.tier === "start") {
        drawPolygon(ctx, n.x, n.y, r, 6, -Math.PI / 2);
      } else if (n.tier === "medium") {
        drawPolygon(ctx, n.x, n.y, r, 4, 0);
      } else if (n.tier === "large") {
        drawPolygon(ctx, n.x, n.y, r, 8, Math.PI / 8);
      } else {
        ctx.beginPath();
        ctx.arc(n.x, n.y, r, 0, Math.PI * 2);
      }

      ctx.fillStyle = simAllocated ? "rgba(255, 207, 84, 0.30)" : "#0d1628";
      ctx.fill();

      ctx.lineWidth = isSelected ? 3.2 : isHover ? 2.6 : 2;
      ctx.strokeStyle = isSelected ? "#ffffff" : simAllocated ? "#ffcf54" : color;
      ctx.stroke();

      ctx.shadowBlur = 0;

      // Center badge text (tier or chassis code)
      ctx.fillStyle = simAllocated ? "#fff3c4" : "#e6eefc";
      ctx.textAlign = "center";
      ctx.textBaseline = "middle";
      if (n.tier === "start") {
        const ch = getChassis(n.chassisId);
        ctx.font = "700 10px monospace";
        ctx.fillText(ch ? ch.code : "START", n.x, n.y);
      } else if (n.tier === "large") {
        ctx.font = "700 11px monospace";
        ctx.fillText(`★${n.cost ?? 3}`, n.x, n.y);
      } else if (n.tier === "medium") {
        ctx.font = "700 10px monospace";
        ctx.fillText(`${n.cost ?? 2}`, n.x, n.y);
      } else {
        ctx.font = "600 9px monospace";
        ctx.fillText(`${n.cost ?? 1}`, n.x, n.y);
      }

      // Node Label below shape (hide small labels when zoomed far out)
      if (state.camera.zoom >= 0.45 || n.tier === "start" || n.tier === "large" || isHover || isSelected) {
        ctx.font = n.tier === "start" || n.tier === "large" ? "700 12px sans-serif" : "500 11px sans-serif";
        ctx.fillStyle = isSelected ? "#ffffff" : "#d7e4fb";
        ctx.fillText(n.name || n.id, n.x, n.y + r + 14);
      }

      ctx.restore();
    }

    // 5. Marquee Selection Box
    if (state.marquee) {
      const x = Math.min(state.marquee.x0, state.marquee.x1);
      const y = Math.min(state.marquee.y0, state.marquee.y1);
      const mw = Math.abs(state.marquee.x1 - state.marquee.x0);
      const mh = Math.abs(state.marquee.y1 - state.marquee.y0);
      ctx.fillStyle = "rgba(69, 230, 255, 0.12)";
      ctx.strokeStyle = "rgba(69, 230, 255, 0.8)";
      ctx.lineWidth = 1.5 / state.camera.zoom;
      ctx.fillRect(x, y, mw, mh);
      ctx.strokeRect(x, y, mw, mh);
    }

    ctx.restore();

    renderMinimap(w, h);
    requestAnimationFrame(render);
  }

  function renderMinimap(viewW, viewH) {
    const mw = el.minimap.width;
    const mh = el.minimap.height;
    miniCtx.clearRect(0, 0, mw, mh);
    miniCtx.fillStyle = "#070b14";
    miniCtx.fillRect(0, 0, mw, mh);

    let minX = -450;
    let maxX = 450;
    let minY = -320;
    let maxY = 320;
    for (const n of state.project.nodes) {
      if (n.x - 80 < minX) minX = n.x - 80;
      if (n.x + 80 > maxX) maxX = n.x + 80;
      if (n.y - 80 < minY) minY = n.y - 80;
      if (n.y + 80 > maxY) maxY = n.y + 80;
    }

    const scale = Math.min((mw - 12) / (maxX - minX), (mh - 12) / (maxY - minY));
    const cx = mw / 2;
    const cy = mh / 2;
    const midX = (minX + maxX) / 2;
    const midY = (minY + maxY) / 2;

    const toMini = (wx, wy) => ({
      x: cx + (wx - midX) * scale,
      y: cy + (wy - midY) * scale,
    });

    miniCtx.strokeStyle = "rgba(128, 162, 214, 0.35)";
    miniCtx.lineWidth = 1;
    for (const e of state.project.edges) {
      const a = getNode(e.from);
      const b = getNode(e.to);
      if (!a || !b) continue;
      const pa = toMini(a.x, a.y);
      const pb = toMini(b.x, b.y);
      miniCtx.beginPath();
      miniCtx.moveTo(pa.x, pa.y);
      miniCtx.lineTo(pb.x, pb.y);
      miniCtx.stroke();
    }

    for (const n of state.project.nodes) {
      const p = toMini(n.x, n.y);
      miniCtx.fillStyle = getNodeColor(n);
      const dotR = n.tier === "start" || n.tier === "large" ? 3 : 2;
      miniCtx.beginPath();
      miniCtx.arc(p.x, p.y, dotR, 0, Math.PI * 2);
      miniCtx.fill();
    }

    // Viewport rect
    const halfW = viewW / (2 * state.camera.zoom);
    const halfH = viewH / (2 * state.camera.zoom);
    const tl = toMini(state.camera.x - halfW, state.camera.y - halfH);
    const br = toMini(state.camera.x + halfW, state.camera.y + halfH);
    miniCtx.strokeStyle = "rgba(69, 230, 255, 0.75)";
    miniCtx.lineWidth = 1;
    miniCtx.strokeRect(tl.x, tl.y, br.x - tl.x, br.y - tl.y);

    el.minimap._bounds = { midX, midY, scale, cx, cy };
  }

  // Tool & Mode Setters
  function setTool(tool) {
    state.tool = tool;
    state.connectOriginId = null;
    for (const btn of el.toolBtns) {
      btn.classList.toggle("active", btn.dataset.tool === tool);
    }
    el.canvas.style.cursor = tool.startsWith("add_") ? "crosshair" : "default";
  }

  function setMode(mode) {
    state.mode = mode;
    el.btnModeEdit.classList.toggle("active", mode === "edit");
    el.btnModeSim.classList.toggle("active", mode === "sim");
    el.editToolsBlock.classList.toggle("hidden", mode !== "edit");
    el.simControlsBlock.classList.toggle("hidden", mode !== "sim");

    if (mode === "sim") {
      state.selectedNodeIds.clear();
      state.selectedEdgeKey = null;
      resetSimulation();
      el.statusHint.textContent = "시뮬레이션 모드: 초록색 테두리의 인접 노드를 클릭해 코어를 투자하거나 해제하세요.";
    } else {
      el.statusHint.textContent = "빈 공간 더블클릭: 노드 생성 · Shift+드래그: 선 연결 · Space+드래그/중클릭: 화면 이동 · 휠: 줌";
    }
    renderInspector();
  }

  // Canvas Mouse Events
  el.canvas.addEventListener("mousedown", (e) => {
    const rect = el.canvas.getBoundingClientRect();
    const sx = e.clientX - rect.left;
    const sy = e.clientY - rect.top;
    const world = screenToWorld(sx, sy);

    // Panning (middle button or Space+left click)
    if (e.button === 1 || (e.button === 0 && state.spaceDown)) {
      e.preventDefault();
      state.panning = {
        startScreenX: sx,
        startScreenY: sy,
        origCamX: state.camera.x,
        origCamY: state.camera.y,
      };
      el.canvas.style.cursor = "grabbing";
      return;
    }

    if (e.button !== 0) return;

    const hitNode = hitTestNode(world.x, world.y);

    // Simulation mode click
    if (state.mode === "sim") {
      if (hitNode) {
        toggleSimNode(hitNode.id);
        state.selectedNodeIds = new Set([hitNode.id]);
        renderInspector();
      }
      return;
    }

    // Add node tools
    if (state.tool.startsWith("add_")) {
      const tier = state.tool.replace("add_", "");
      addNode(tier, world.x, world.y);
      return;
    }

    // Connect tool
    if (state.tool === "connect") {
      if (hitNode) {
        if (!state.connectOriginId) {
          state.connectOriginId = hitNode.id;
        } else if (state.connectOriginId === hitNode.id) {
          state.connectOriginId = null;
        } else {
          toggleEdge(state.connectOriginId, hitNode.id);
          state.connectOriginId = null;
        }
      } else {
        state.connectOriginId = null;
      }
      return;
    }

    // Select tool
    if (hitNode) {
      if (e.shiftKey) {
        // Shift + Drag from node creates/toggles edge
        state.dragConnect = { fromId: hitNode.id, x: world.x, y: world.y };
        return;
      }

      if (e.ctrlKey || e.metaKey) {
        if (state.selectedNodeIds.has(hitNode.id)) {
          state.selectedNodeIds.delete(hitNode.id);
        } else {
          state.selectedNodeIds.add(hitNode.id);
        }
      } else if (!state.selectedNodeIds.has(hitNode.id)) {
        state.selectedNodeIds = new Set([hitNode.id]);
      }
      state.selectedEdgeKey = null;

      const origPositions = new Map();
      for (const id of state.selectedNodeIds) {
        const n = getNode(id);
        if (n) origPositions.set(id, { x: n.x, y: n.y });
      }
      state.draggingNodes = {
        startWorldX: world.x,
        startWorldY: world.y,
        origPositions,
        moved: false,
      };
      renderInspector();
      return;
    }

    // Edge click
    const hitEdge = hitTestEdge(world.x, world.y);
    if (hitEdge) {
      state.selectedNodeIds.clear();
      state.selectedEdgeKey = hitEdge;
      renderInspector();
      return;
    }

    // Empty space -> Marquee select
    state.selectedNodeIds.clear();
    state.selectedEdgeKey = null;
    state.marquee = { x0: world.x, y0: world.y, x1: world.x, y1: world.y };
    renderInspector();
  });

  window.addEventListener("mousemove", (e) => {
    const rect = el.canvas.getBoundingClientRect();
    const sx = e.clientX - rect.left;
    const sy = e.clientY - rect.top;
    const world = screenToWorld(sx, sy);
    state.cursorWorld = world;
    el.cursorCoord.textContent = `X: ${Math.round(world.x)}, Y: ${Math.round(world.y)}`;

    if (state.panning) {
      const dx = (sx - state.panning.startScreenX) / state.camera.zoom;
      const dy = (sy - state.panning.startScreenY) / state.camera.zoom;
      state.camera.x = state.panning.origCamX - dx;
      state.camera.y = state.panning.origCamY - dy;
      return;
    }

    if (state.dragConnect) {
      state.dragConnect.x = world.x;
      state.dragConnect.y = world.y;
      const target = hitTestNode(world.x, world.y);
      state.hoverNodeId = target ? target.id : null;
      return;
    }

    if (state.draggingNodes) {
      const dx = world.x - state.draggingNodes.startWorldX;
      const dy = world.y - state.draggingNodes.startWorldY;
      if (Math.hypot(dx, dy) > 2) {
        state.draggingNodes.moved = true;
      }
      for (const [id, orig] of state.draggingNodes.origPositions.entries()) {
        const n = getNode(id);
        if (n) {
          n.x = snap(orig.x + dx);
          n.y = snap(orig.y + dy);
        }
      }
      if (state.selectedNodeIds.size === 1) {
        const only = getNode([...state.selectedNodeIds][0]);
        if (only) {
          el.inpX.value = Math.round(only.x);
          el.inpY.value = Math.round(only.y);
        }
      }
      return;
    }

    if (state.marquee) {
      state.marquee.x1 = world.x;
      state.marquee.y1 = world.y;
      return;
    }

    const hitNode = hitTestNode(world.x, world.y);
    state.hoverNodeId = hitNode ? hitNode.id : null;
    state.hoverEdgeKey = hitNode ? null : hitTestEdge(world.x, world.y);
  });

  window.addEventListener("mouseup", (e) => {
    if (state.panning) {
      state.panning = null;
      el.canvas.style.cursor = state.tool.startsWith("add_") ? "crosshair" : "default";
      return;
    }

    if (state.dragConnect) {
      const rect = el.canvas.getBoundingClientRect();
      const world = screenToWorld(e.clientX - rect.left, e.clientY - rect.top);
      const target = hitTestNode(world.x, world.y);
      if (target && target.id !== state.dragConnect.fromId) {
        toggleEdge(state.dragConnect.fromId, target.id);
      }
      state.dragConnect = null;
      return;
    }

    if (state.draggingNodes) {
      if (state.draggingNodes.moved) {
        pushHistory();
      }
      state.draggingNodes = null;
      return;
    }

    if (state.marquee) {
      const minX = Math.min(state.marquee.x0, state.marquee.x1);
      const maxX = Math.max(state.marquee.x0, state.marquee.x1);
      const minY = Math.min(state.marquee.y0, state.marquee.y1);
      const maxY = Math.max(state.marquee.y0, state.marquee.y1);
      if (maxX - minX > 4 || maxY - minY > 4) {
        const picked = new Set();
        for (const n of state.project.nodes) {
          if (n.x >= minX && n.x <= maxX && n.y >= minY && n.y <= maxY) {
            picked.add(n.id);
          }
        }
        state.selectedNodeIds = picked;
        renderInspector();
      }
      state.marquee = null;
    }
  });

  el.canvas.addEventListener("dblclick", (e) => {
    if (state.mode !== "edit") return;
    const rect = el.canvas.getBoundingClientRect();
    const world = screenToWorld(e.clientX - rect.left, e.clientY - rect.top);
    if (hitTestNode(world.x, world.y)) return;
    const tier = state.tool.startsWith("add_") ? state.tool.replace("add_", "") : "small";
    addNode(tier, world.x, world.y);
  });

  el.canvas.addEventListener(
    "wheel",
    (e) => {
      e.preventDefault();
      const rect = el.canvas.getBoundingClientRect();
      const sx = e.clientX - rect.left;
      const sy = e.clientY - rect.top;
      const before = screenToWorld(sx, sy);
      const factor = e.deltaY < 0 ? 1.12 : 0.89;
      state.camera.zoom = Math.max(0.15, Math.min(3.0, state.camera.zoom * factor));
      const after = screenToWorld(sx, sy);
      state.camera.x += before.x - after.x;
      state.camera.y += before.y - after.y;
      el.zoomReadout.textContent = `${Math.round(state.camera.zoom * 100)}%`;
    },
    { passive: false }
  );

  el.minimap.addEventListener("mousedown", (e) => {
    const b = el.minimap._bounds;
    if (!b) return;
    const rect = el.minimap.getBoundingClientRect();
    const mx = e.clientX - rect.left;
    const my = e.clientY - rect.top;
    state.camera.x = b.midX + (mx - b.cx) / b.scale;
    state.camera.y = b.midY + (my - b.cy) / b.scale;
  });

  // Keyboard Shortcuts
  window.addEventListener("keydown", (e) => {
    const tag = document.activeElement?.tagName;
    const inInput = tag === "INPUT" || tag === "TEXTAREA" || tag === "SELECT";

    if (e.code === "Space" && !inInput) {
      e.preventDefault();
      state.spaceDown = true;
      el.canvas.style.cursor = "grab";
      return;
    }

    if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === "z" && !inInput) {
      e.preventDefault();
      if (e.shiftKey) redo();
      else undo();
      return;
    }
    if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === "y" && !inInput) {
      e.preventDefault();
      redo();
      return;
    }
    if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === "d" && !inInput && state.mode === "edit") {
      e.preventDefault();
      duplicateSelection(0);
      return;
    }

    if (inInput) return;

    const key = e.key.toLowerCase();
    if (key === "q") setTool("select");
    else if (key === "e") setTool("connect");
    else if (key === "1") setTool("add_small");
    else if (key === "2") setTool("add_medium");
    else if (key === "3") setTool("add_large");
    else if (key === "4") setTool("add_start");
    else if (key === "g") {
      state.snapGrid = !state.snapGrid;
      el.btnToggleGrid.classList.toggle("active", state.snapGrid);
    } else if (key === "r") {
      state.showRadial = !state.showRadial;
      el.btnToggleRadial.classList.toggle("active", state.showRadial);
    } else if (key === "f") {
      fitView();
    } else if ((e.key === "Delete" || e.key === "Backspace") && state.mode === "edit") {
      deleteSelection();
    } else if (e.key === "Escape") {
      state.connectOriginId = null;
      state.dragConnect = null;
      el.luaModal.classList.add("hidden");
      el.chassisModal.classList.add("hidden");
    }
  });

  window.addEventListener("keyup", (e) => {
    if (e.code === "Space") {
      state.spaceDown = false;
      el.canvas.style.cursor = state.tool.startsWith("add_") ? "crosshair" : "default";
    }
  });

  // Inspector Bindings
  function getSingleSelectedNode() {
    if (state.selectedNodeIds.size !== 1) return null;
    return getNode([...state.selectedNodeIds][0]);
  }

  el.inpId.addEventListener("change", () => {
    const node = getSingleSelectedNode();
    if (!node) return;
    const nextId = el.inpId.value.trim().replace(/[^a-zA-Z0-9_]/g, "_");
    if (!nextId || nextId === node.id) {
      el.inpId.value = node.id;
      return;
    }
    if (state.project.nodes.some((n) => n.id === nextId)) {
      alert(`이미 존재하는 ID입니다: ${nextId}`);
      el.inpId.value = node.id;
      return;
    }
    const oldId = node.id;
    node.id = nextId;
    for (const e of state.project.edges) {
      if (e.from === oldId) e.from = nextId;
      if (e.to === oldId) e.to = nextId;
    }
    state.selectedNodeIds = new Set([nextId]);
    pushHistory();
    refreshAllUI();
  });

  el.inpName.addEventListener("input", () => {
    const node = getSingleSelectedNode();
    if (!node) return;
    node.name = el.inpName.value;
    saveToStorage();
    renderValidation();
  });
  el.inpName.addEventListener("change", () => pushHistory());

  el.inpTier.addEventListener("change", () => {
    const node = getSingleSelectedNode();
    if (!node) return;
    node.tier = el.inpTier.value;
    if (node.tier === "start") {
      node.cost = 0;
      if (!node.chassisId) node.chassisId = state.project.chassis[0]?.id || "striker";
    } else {
      node.chassisId = null;
      node.cost = TIER_META[node.tier]?.defaultCost ?? 1;
    }
    pushHistory();
    refreshAllUI();
  });

  el.inpCost.addEventListener("change", () => {
    const node = getSingleSelectedNode();
    if (!node) return;
    node.cost = Math.max(0, parseInt(el.inpCost.value, 10) || 0);
    pushHistory();
    renderInspector();
  });

  el.inpChassis.addEventListener("change", () => {
    const node = getSingleSelectedNode();
    if (!node) return;
    node.chassisId = el.inpChassis.value;
    pushHistory();
    refreshAllUI();
  });

  el.inpBranch.addEventListener("change", () => {
    const node = getSingleSelectedNode();
    if (!node) return;
    node.branch = el.inpBranch.value;
    pushHistory();
    renderInspector();
  });

  el.inpIcon.addEventListener("change", () => {
    const node = getSingleSelectedNode();
    if (!node) return;
    node.icon = el.inpIcon.value.trim();
    pushHistory();
  });

  el.inpX.addEventListener("change", () => {
    const node = getSingleSelectedNode();
    if (!node) return;
    node.x = Number(el.inpX.value) || 0;
    pushHistory();
  });

  el.inpY.addEventListener("change", () => {
    const node = getSingleSelectedNode();
    if (!node) return;
    node.y = Number(el.inpY.value) || 0;
    pushHistory();
  });

  el.inpDesc.addEventListener("change", () => {
    const node = getSingleSelectedNode();
    if (!node) return;
    node.description = el.inpDesc.value;
    pushHistory();
  });

  el.inpCustom.addEventListener("change", () => {
    const node = getSingleSelectedNode();
    if (!node) return;
    node.customEffect = el.inpCustom.value;
    pushHistory();
  });

  el.btnAddMod.addEventListener("click", () => {
    const node = getSingleSelectedNode();
    if (!node) return;
    if (!Array.isArray(node.modifiers)) node.modifiers = [];
    node.modifiers.push({ stat: "", op: "add", value: "" });
    pushHistory();
    renderModifiersEditor(node, node.modifiers.length - 1);
  });

  // Multi-selection actions
  el.btnApplyMultiBranch.addEventListener("click", () => {
    for (const id of state.selectedNodeIds) {
      const n = getNode(id);
      if (n) n.branch = el.multiBranchSelect.value;
    }
    pushHistory();
  });

  el.btnApplyMultiCost.addEventListener("click", () => {
    const cost = Math.max(0, parseInt(el.multiCostInput.value, 10) || 0);
    for (const id of state.selectedNodeIds) {
      const n = getNode(id);
      if (n && n.tier !== "start") n.cost = cost;
    }
    pushHistory();
  });

  el.btnConnectChain.addEventListener("click", () => {
    const ids = [...state.selectedNodeIds];
    if (ids.length < 2) return;
    for (let i = 0; i < ids.length - 1; i += 1) {
      const key = edgeKey(ids[i], ids[i + 1]);
      if (!state.project.edges.some((e) => edgeKey(e.from, e.to) === key)) {
        state.project.edges.push({ from: ids[i], to: ids[i + 1] });
      }
    }
    pushHistory();
    refreshAllUI();
  });

  el.btnAlignGrid.addEventListener("click", () => {
    for (const id of state.selectedNodeIds) {
      const n = getNode(id);
      if (n) {
        n.x = Math.round(n.x / GRID_STEP) * GRID_STEP;
        n.y = Math.round(n.y / GRID_STEP) * GRID_STEP;
      }
    }
    pushHistory();
  });

  // Toolbar & Modal Bindings
  el.btnModeEdit.addEventListener("click", () => setMode("edit"));
  el.btnModeSim.addEventListener("click", () => setMode("sim"));
  el.btnUndo.addEventListener("click", undo);
  el.btnRedo.addEventListener("click", redo);

  el.btnToggleGrid.addEventListener("click", () => {
    state.snapGrid = !state.snapGrid;
    el.btnToggleGrid.classList.toggle("active", state.snapGrid);
  });

  el.btnToggleRadial.addEventListener("click", () => {
    state.showRadial = !state.showRadial;
    el.btnToggleRadial.classList.toggle("active", state.showRadial);
  });

  el.btnFitView.addEventListener("click", fitView);

  el.btnResetEight.addEventListener("click", () => {
    if (!confirm("현재 캔버스를 비우고 PoE식 8개 기본 스타팅만 배치된 상태로 초기화할까요?")) return;
    state.project = createDefaultProject();
    state.selectedNodeIds.clear();
    state.selectedEdgeKey = null;
    state.chassisFilter = null;
    pushHistory();
    refreshAllUI();
    fitView();
  });

  for (const btn of el.toolBtns) {
    btn.addEventListener("click", () => setTool(btn.dataset.tool));
  }

  el.btnDuplicate.addEventListener("click", () => duplicateSelection(0));
  el.btnRotate45.addEventListener("click", () => duplicateSelection(45));
  el.btnDeleteSelected.addEventListener("click", deleteSelection);
  el.btnDeleteEdge.addEventListener("click", deleteSelection);

  el.btnShowAllChassis.addEventListener("click", () => {
    state.chassisFilter = null;
    renderChassisUI();
  });

  el.simChassisSelect.addEventListener("change", () => {
    state.sim.chassisId = el.simChassisSelect.value;
    resetSimulation();
  });

  el.simBudgetInput.addEventListener("change", () => {
    state.sim.budget = Math.max(0, parseInt(el.simBudgetInput.value, 10) || 0);
    renderSimPanel();
  });

  el.btnSimReset.addEventListener("click", resetSimulation);

  // Import Lua
  el.btnImportLua.addEventListener("click", () => el.fileImportLua.click());
  el.fileImportLua.addEventListener("change", (e) => {
    const file = e.target.files?.[0];
    if (!file) return;
    const reader = new FileReader();
    reader.onload = () => {
      try {
        const parsed = parseLuaTechTree(String(reader.result));
        migrateLegacyChassis(parsed);
        state.project = parsed;
        state.selectedNodeIds.clear();
        state.selectedEdgeKey = null;
        state.chassisFilter = null;
        pushHistory();
        refreshAllUI();
        fitView();
      } catch (err) {
        alert(`Lua 불러오기 실패: ${err.message}`);
      }
    };
    reader.readAsText(file, "utf-8");
    e.target.value = "";
  });

  // Import / Export JSON
  el.btnImportJson.addEventListener("click", () => el.fileImportJson.click());
  el.fileImportJson.addEventListener("change", (e) => {
    const file = e.target.files?.[0];
    if (!file) return;
    const reader = new FileReader();
    reader.onload = () => {
      try {
        const parsed = JSON.parse(String(reader.result));
        if (!Array.isArray(parsed.nodes) || !Array.isArray(parsed.edges)) {
          throw new Error("nodes 또는 edges 배열이 없습니다.");
        }
        if (!Array.isArray(parsed.chassis) || parsed.chassis.length === 0) {
          parsed.chassis = createDefaultProject().chassis;
        }
        migrateLegacyChassis(parsed);
        state.project = parsed;
        state.selectedNodeIds.clear();
        state.selectedEdgeKey = null;
        pushHistory();
        refreshAllUI();
        fitView();
      } catch (err) {
        alert(`JSON 불러오기 실패: ${err.message}`);
      }
    };
    reader.readAsText(file, "utf-8");
    e.target.value = "";
  });

  el.btnExportJson.addEventListener("click", () => {
    downloadFile("tech_tree_project.json", JSON.stringify(state.project, null, 2), "application/json");
  });

  // Lua Export Modal
  el.btnExportLua.addEventListener("click", () => {
    el.luaOutputArea.value = generateLuaExport(state.project);
    el.luaCopyStatus.textContent = "";
    el.luaModal.classList.remove("hidden");
  });

  el.btnCloseLuaModal.addEventListener("click", () => el.luaModal.classList.add("hidden"));

  el.btnCopyLua.addEventListener("click", async () => {
    try {
      await navigator.clipboard.writeText(el.luaOutputArea.value);
      el.luaCopyStatus.textContent = "클립보드에 복사되었습니다.";
    } catch (_) {
      el.luaOutputArea.select();
      document.execCommand("copy");
      el.luaCopyStatus.textContent = "복사 완료";
    }
  });

  el.btnDownloadLua.addEventListener("click", () => {
    downloadFile("tech_tree_data.lua", el.luaOutputArea.value, "text/plain;charset=utf-8");
  });

  // Add / Edit Chassis Modal
  el.btnAddChassis.addEventListener("click", () => openChassisModal(null));

  const closeChassisModal = () => {
    state.editingChassisId = null;
    el.chassisModal.classList.add("hidden");
  };
  el.btnCloseChassisModal.addEventListener("click", closeChassisModal);
  el.btnCancelChassis.addEventListener("click", closeChassisModal);

  el.btnConfirmChassis.addEventListener("click", () => {
    const id = el.newChassisId.value.trim().replace(/[^a-zA-Z0-9_]/g, "_");
    const code = el.newChassisCode.value.trim() || id.toUpperCase().slice(0, 6);
    const name = el.newChassisName.value.trim() || id;
    const color = el.newChassisColor.value || "#45e6ff";

    if (!id) {
      alert("섀시 ID를 입력하세요.");
      return;
    }

    const editingId = state.editingChassisId;
    if (editingId) {
      if (state.project.chassis.some((c) => c.id === id && c.id !== editingId)) {
        alert(`이미 존재하는 섀시 ID입니다: ${id}`);
        return;
      }
      const ch = getChassis(editingId);
      if (ch) {
        ch.id = id;
        ch.code = code;
        ch.name = name;
        ch.color = color;
        if (id !== editingId) {
          for (const n of state.project.nodes) {
            if (n.tier === "start" && n.chassisId === editingId) {
              n.chassisId = id;
            }
          }
          if (state.chassisFilter === editingId) {
            state.chassisFilter = id;
          }
          if (state.sim.chassisId === editingId) {
            state.sim.chassisId = id;
          }
        }
      }
    } else {
      if (state.project.chassis.some((c) => c.id === id)) {
        alert(`이미 존재하는 섀시 ID입니다: ${id}`);
        return;
      }
      state.project.chassis.push({ id, code, name, color });
    }

    pushHistory();
    refreshAllUI();
    closeChassisModal();
  });

  // Boot
  window.addEventListener("resize", resizeCanvas);
  populateBranchDropdowns();
  populateStatDatalist();
  loadFromStorage();
  resizeCanvas();
  pushHistory();
  refreshAllUI();
  fitView();
  requestAnimationFrame(render);
})();
