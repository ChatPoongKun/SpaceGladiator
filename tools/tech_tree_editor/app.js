(() => {
  "use strict";

  const STORAGE_KEY = "spacegladiator_concentric_tree_v3";
  const RING_STEP = 110;
  const MAX_RINGS = 10;
  const SPOKE_STEP = 30; // 30° invisible radial highways for moving outward
  const MAX_HISTORY = 80;

  const TIER_META = {
    start: { label: "START", radius: 28, defaultCost: 0 },
    small: { label: "소", radius: 15, defaultCost: 1 },
    medium: { label: "중", radius: 22, defaultCost: 2 },
    large: { label: "대", radius: 29, defaultCost: 3 },
  };

  const NODE_TYPE_LABELS = {
    module: "모듈 해금",
    rig: "리그 해금",
    upgrade: "강화 (인런 보너스 포함)",
  };

  const CAT_LABELS = {
    any: "공용/무관",
    weapon: "무기 공용",
    primary_weapon: "주무기",
    secondary_weapon: "보조무기",
    defense: "방호",
    thruster: "추진기",
    generator: "제너레이터",
  };

  function normalizeNodeType(rawType, tier) {
    if (rawType === "module" || rawType === "rig" || rawType === "upgrade") return rawType;
    if (rawType === "module_existing" || rawType === "module_new" || rawType === "module_variant") return "module";
    if (rawType === "rig_special") return "rig";
    if (rawType === "stat" || rawType === "slot_expand" || rawType === "exclusive_mod" || rawType === "run_rule") return "upgrade";
    return tier === "large" ? "module" : tier === "medium" ? "rig" : "upgrade";
  }

  function migrateProject(proj) {
    if (!proj || !proj.trees) return proj;
    const validCats = new Set(Object.keys(CAT_LABELS));
    for (const tree of Object.values(proj.trees)) {
      if (!tree || !Array.isArray(tree.nodes)) continue;
      tree.nodes.forEach(n => {
        if (!n) return;
        n.nodeType = n.tier === "start" ? "upgrade" : normalizeNodeType(n.nodeType, n.tier);
        n.category = n.nodeType === "upgrade" || !validCats.has(n.category) ? "any" : n.category;
        n.unlockScope = n.unlockScope === "account" ? "account" : "chassis";
        delete n.exclusiveGroup;
      });
    }
    return proj;
  }

  function createDefaultProject() {
    const chassisList = [
      { id: "striker", code: "STR-01", name: "스트라이커 MK-I", color: "#45e6ff", description: "고속 기동·탄막 회피·관성 사격에 특화된 경량 기체" },
      { id: "vanguard", code: "VNG-02", name: "뱅가드", color: "#ff7c5c", description: "화염 돌진과 정면 충각, 충돌 아머 갈취에 특화된 돌격 기체" },
      { id: "reaper", code: "RPR-03", name: "리퍼", color: "#b07cff", description: "탄막 요격과 즉각 제동, 영거리 근접 폭딜에 특화된 기체" },
      { id: "juggernaut", code: "JUG-04", name: "저거넛", color: "#ffcf54", description: "과적 무시 초중량 탑재와 아머·헐 탱킹, 광역 포격 요새" },
      { id: "hive", code: "HIV-05", name: "하이브", color: "#44f5a8", description: "자율 드론 군집과 에너지 상시 점유 시너지에 특화된 항모" },
      { id: "aegis", code: "AEG-06", name: "이지스", color: "#6ea8ff", description: "EMP 마비·탄막 감속 역장과 대형 실드 순환에 특화된 전술 기체" },
      { id: "destroyer", code: "DST-07", name: "디스트로이어", color: "#ff5c7c", description: "다중 탄막·연쇄 광선·오버드라이브 한계 돌파 화력 기체" },
      { id: "specter", code: "SPC-08", name: "스펙터", color: "#45f0df", description: "지연 기뢰·홀로그램 잔상·은신 교차 사격에 특화된 기만 기체" },
    ];

    const trees = {};
    chassisList.forEach(ch => {
      trees[ch.id] = {
        nodes: [
          {
            id: "start_" + ch.id,
            name: ch.name,
            tier: "start",
            ring: 0,
            angleDeg: 0,
            nodeType: "upgrade",
            category: "any",
            unlockScope: "chassis",
            cost: 0,
            designSpec: ch.description,
          },
        ],
        edges: [],
      };
    });

    // Pre-populate Striker MK-I full draft (38 nodes: 1 Start + 11 Small + 10 Medium + 16 Large, 3 ANDx2)
    trees.striker.nodes.push(
      // --- Ring 1: 초반 안전 소형 스탯 보정 (120° 삼각 궤도) ---
      { id: "str_s_shield1", name: "실드 보강 +15", tier: "small", ring: 1, angleDeg: 150, nodeType: "upgrade", category: "any", unlockScope: "chassis", cost: 1, designSpec: "스트라이커 최대 실드 +15. 초반 피격 여유를 보정하는 안전한 영구 스탯." },
      { id: "str_s_regen1", name: "실드 재생 +6%", tier: "small", ring: 1, angleDeg: 270, nodeType: "upgrade", category: "any", unlockScope: "chassis", cost: 1, designSpec: "실드 재생 속도 +6%. 중첩되어도 성능 폭발이 없는 안정적 유지력 보정." },
      { id: "str_s_brake1", name: "브레이크 효율 +10%", tier: "small", ring: 1, angleDeg: 30, nodeType: "upgrade", category: "any", unlockScope: "chassis", cost: 1, designSpec: "기체 감속(브레이크) 효율 +10%. 고속 기동 후 정지·방향 전환 조작감 향상." },

      // --- Ring 2: 1차 대형 모듈 해금 + 위성 소형 스탯 ---
      { id: "str_railgun", name: "레일건", tier: "large", ring: 2, angleDeg: 150, nodeType: "module", category: "primary_weapon", unlockScope: "account", cost: 3, designSpec: "기존 모듈(railgun) 계정 공용 해금. 충전할수록 위력·사거리·탄속이 강화되는 고속 관통 전자기포." },
      { id: "str_s_weight1", name: "모듈 무게 -4%", tier: "small", ring: 2, angleDeg: 110, nodeType: "upgrade", category: "any", unlockScope: "chassis", cost: 1, designSpec: "장착 모듈 총 중량 -4%. 과적 부담을 소폭 낮춰주는 안전한 조합 편의 스탯." },
      { id: "str_vector", name: "벡터 엔진", tier: "large", ring: 2, angleDeg: 270, nodeType: "module", category: "thruster", unlockScope: "account", cost: 3, designSpec: "기존 모듈(vector engine) 계정 공용 해금. 에너지 소비가 극도로 낮아 짧은 부스트를 자주 반복 가능." },
      { id: "str_s_armor1", name: "아머 보강 +20", tier: "small", ring: 2, angleDeg: 234, nodeType: "upgrade", category: "any", unlockScope: "chassis", cost: 1, designSpec: "스트라이커 최대 아머 +20. 실드 붕괴 후 버틸 수 있는 기초 체급 보정." },
      { id: "str_ion", name: "초경량 이온엔진", tier: "large", ring: 2, angleDeg: 30, nodeType: "module", category: "thruster", unlockScope: "account", cost: 3, designSpec: "기존 모듈(ultralight ion engine) 계정 공용 해금. 극경량·초고속 선회, 낮은 감속." },
      { id: "str_s_weight2", name: "모듈 무게 -4%", tier: "small", ring: 2, angleDeg: 350, nodeType: "upgrade", category: "any", unlockScope: "chassis", cost: 1, designSpec: "장착 모듈 총 중량 -4%. 경량 기동 빌드의 중량 여유 확보." },

      // --- Ring 3: 1차 특수 리그(중형) 나선 확장 ---
      { id: "str_rig_pierce", name: "관통·과충전 리그", tier: "medium", ring: 3, angleDeg: 168, nodeType: "rig", category: "weapon", unlockScope: "account", cost: 2, designSpec: "무기 공용 특수 리그 2종 해금: ① 일반 투사체에 관통 +1 부여(위력 -15%) ② 충전/단발 무기 최대 배율 증가(배터리 소모 +20%)." },
      { id: "str_rig_pulse_boost", name: "단속 점화 리그", tier: "medium", ring: 3, angleDeg: 288, nodeType: "rig", category: "any", unlockScope: "account", cost: 2, designSpec: "카테고리 무관 특수 리그 2종 해금: ① 부스트 지속시간 -30% 대신 쿨·소모 대폭 감소 ② 부스트 종료 직후 0.6초간 선회력 급증." },
      { id: "str_rig_drift", name: "관성 드리프트 리그", tier: "medium", ring: 3, angleDeg: 48, nodeType: "rig", category: "any", unlockScope: "account", cost: 2, designSpec: "카테고리 무관 특수 리그 2종 해금: ① 급선회(드리프트) 중 받는 피해 12% 경감 ② 장착 모듈 중량 -15%(위력/내구 -5%)." },

      // --- Ring 4: 2차 연계 대형 모듈 + 첫 ANDx2 합류 + 위성 소형 스탯 ---
      { id: "str_burst_gen", name: "버스트 제너레이터", tier: "large", ring: 4, angleDeg: 180, nodeType: "module", category: "generator", unlockScope: "account", cost: 3, designSpec: "기존 모듈(burst generator) 계정 공용 해금. 충전 속도가 매우 높지만 에너지 소모 시 잠시 충전 중단. 레일건 리듬과 시너지." },
      { id: "str_s_turn1", name: "선회 속도 +8%", tier: "small", ring: 4, angleDeg: 144, nodeType: "upgrade", category: "any", unlockScope: "chassis", cost: 1, designSpec: "기체 회전 속도 +8%. 조작감 개선용 안전 소형 노드." },
      { id: "str_barrier_coil", name: "과충전 배리어 코일", tier: "large", ring: 4, angleDeg: 300, nodeType: "module", category: "defense", unlockScope: "account", cost: 3, designSpec: "기존 모듈(overcharge barrier coil) 계정 공용 해금. 부스트 발동 시 잉여 출력을 전환해 짧은 시간 동안 실드 강제 회복." },
      { id: "str_s_shield2", name: "실드 보강 +20", tier: "small", ring: 4, angleDeg: 264, nodeType: "upgrade", category: "any", unlockScope: "chassis", cost: 1, designSpec: "스트라이커 최대 실드 +20." },
      { id: "str_rule_reroll", name: "인런 리그 리롤 +1", tier: "medium", ring: 4, angleDeg: 0, nodeType: "upgrade", category: "any", unlockScope: "account", cost: 2, designSpec: "[AND 합류] 과충전 배리어 코일 + 위상 회피막 모두 해금 시 개방. 인런 리그 선택지 등장 시 1회 무료 재추첨 권한 영구 해금." },
      { id: "str_phase_evade", name: "위상 회피막", tier: "large", ring: 4, angleDeg: 60, nodeType: "module", category: "defense", unlockScope: "account", cost: 3, designSpec: "기존 모듈(phase evasion membrane) 계정 공용 해금. 고속 이동 중 적 탄환을 일정 확률로 회피하는 경량 위상막." },
      { id: "str_s_brake2", name: "브레이크 효율 +10%", tier: "small", ring: 4, angleDeg: 96, nodeType: "upgrade", category: "any", unlockScope: "chassis", cost: 1, designSpec: "감속 효율 +10%. 키네틱 다이나모의 감속 회생 발동을 더 매끄럽게 보조." },

      // --- Ring 5: 2차 특수 리그(중형) → 궤도 호 → 3차 심층 대형 모듈 ---
      { id: "str_rig_burst_shot", name: "간헐 과부하 리그", tier: "medium", ring: 5, angleDeg: 180, nodeType: "rig", category: "any", unlockScope: "account", cost: 2, designSpec: "카테고리 무관 특수 리그 2종 해금: ① 1.5초 이상 미사격 후 첫 발 위력 +30% ② 배터리 충전 재개 시 짧은 가속 보너스." },
      { id: "str_slingshot", name: "관성 슬링샷 런처", tier: "large", ring: 5, angleDeg: 210, nodeType: "module", category: "secondary_weapon", unlockScope: "account", cost: 3, designSpec: "신규 보조무기: 발사 순간 기체의 현재 이동 속도 벡터를 투사체에 합산. 고속 기동·드리프트 중 쏠수록 탄속과 위력이 폭증." },
      { id: "str_rig_boost_shield", name: "부스트 실드 리그", tier: "medium", ring: 5, angleDeg: 300, nodeType: "rig", category: "any", unlockScope: "account", cost: 2, designSpec: "카테고리 무관 특수 리그 해금: 부스트 발동 시 소량 실드 강제 회복(과충전 배리어 코일 본체의 40% 수준, onBoostShieldRegen 중첩 가산)." },
      { id: "str_phase_shift", name: "위상 이동 추진기", tier: "large", ring: 5, angleDeg: 330, nodeType: "module", category: "thruster", unlockScope: "account", cost: 3, designSpec: "기존 모듈(phase shift thruster) 계정 공용 해금. 부스트 시 전방 순간 위상 도약 + 부스트 연계 효과 정상 발동." },
      { id: "str_rig_speed_evade", name: "고속 위상 회피 리그", tier: "medium", ring: 5, angleDeg: 60, nodeType: "rig", category: "any", unlockScope: "account", cost: 2, designSpec: "카테고리 무관 특수 리그 해금: 이동 속력에 비례해 탄막 회피 확률 부여(위상 회피막 본체의 45% 수준, 실드 용량 -10%)." },
      { id: "str_kinetic_dynamo", name: "키네틱 다이나모", tier: "large", ring: 5, angleDeg: 90, nodeType: "module", category: "generator", unlockScope: "account", cost: 3, designSpec: "기존 모듈(kinetic dynamo) 계정 공용 해금. 자연 충전은 느리지만 감속할 때마다 운동 에너지를 배터리로 회수." },

      // --- Ring 6: 3차 심층 리그 + 핵심 ANDx2 합류 대형 노드 2종 ---
      { id: "str_rig_doppler", name: "도플러 증폭 리그", tier: "medium", ring: 6, angleDeg: 186, nodeType: "rig", category: "weapon", unlockScope: "account", cost: 2, designSpec: "무기 공용 특수 리그 2종 해금: ① 기체 현재 속력 비례 투사체 위력 최대 +25% ② 탄속이 높을수록 사거리·관통 유지율 증가." },
      { id: "str_phase_railgun", name: "위상 잔상 레일건", tier: "large", ring: 6, angleDeg: 270, nodeType: "module", category: "primary_weapon", unlockScope: "account", cost: 3, designSpec: "[AND 합류 · Mk.II 변종] 관성 슬링샷 + 위상 이동 추진기 모두 해금 시 개방. 위상 도약 직후 0.8초 내 사격 시 충전 없이 풀차지 관통탄 발사." },
      { id: "str_flex_slot", name: "범용 하드포인트 +1", tier: "large", ring: 6, angleDeg: 30, nodeType: "upgrade", category: "any", unlockScope: "chassis", cost: 3, designSpec: "[AND 합류 · 구조 확장] 위상 이동 추진기 + 키네틱 다이나모 모두 해금 시 개방. 스트라이커에 5개 카테고리 무관 추가 슬롯 1칸 증설." },
      { id: "str_rig_regen_brake", name: "회생 제동 리그", tier: "medium", ring: 6, angleDeg: 114, nodeType: "rig", category: "any", unlockScope: "account", cost: 2, designSpec: "카테고리 무관 특수 리그 해금: 감속 시 운동 에너지의 일부를 배터리로 회수(키네틱 다이나모 본체의 40% 수준) + 급제동 중 집탄 안정화." },

      // --- Ring 7: 외곽 별자리 크라운 (최종 특화 무기 + 프레임 개조) ---
      { id: "str_ricochet", name: "펄스 리코셰 캐논", tier: "large", ring: 7, angleDeg: 168, nodeType: "module", category: "primary_weapon", unlockScope: "account", cost: 3, designSpec: "신규 주무기: 아레나 경계나 적에게 닿으면 고속 도탄(최대 3회)되며 튕길 때마다 위력이 증폭되는 기교파 경량포." },
      { id: "str_s_armor2", name: "아머 보강 +25", tier: "small", ring: 7, angleDeg: 270, nodeType: "upgrade", category: "any", unlockScope: "chassis", cost: 1, designSpec: "최종 프레임 개조 진입 전 아머 +25 보정." },
      { id: "str_ex_ultralight", name: "초경량 프레임 개조", tier: "large", ring: 7, angleDeg: 238, nodeType: "upgrade", category: "any", unlockScope: "chassis", cost: 3, designSpec: "최대 허용 중량 -25%, 대신 기체 최고 속력·탄속·고속 회피 효율 대폭 상승. 아머리에서 무료 전환." },
      { id: "str_rig_quantum_leap", name: "양자 도약 회피 리그", tier: "medium", ring: 7, angleDeg: 330, nodeType: "rig", category: "any", unlockScope: "account", cost: 2, designSpec: "카테고리 무관 특수 리그 해금: 부스트/도약 발동 중 적 탄막 완전 회피(범위 피해 제외, 부스트 에너지 소모 +15%)." },
      { id: "str_counter_flare", name: "카운터 플레어 포드", tier: "large", ring: 7, angleDeg: 356, nodeType: "module", category: "secondary_weapon", unlockScope: "account", cost: 3, designSpec: "신규 보조무기: 적 탄막 그레이즈 회피 또는 위상 도약 성공 시 자동으로 반격 유도탄을 1발 장전·사출." },
      { id: "str_s_weight3", name: "모듈 무게 -5%", tier: "small", ring: 7, angleDeg: 30, nodeType: "upgrade", category: "any", unlockScope: "chassis", cost: 1, designSpec: "최종 프레임 개조 진입 전 장착 모듈 총 중량 -5% 보정." },
      { id: "str_ex_interceptor", name: "중무장 인터셉터 개조", tier: "large", ring: 7, angleDeg: 62, nodeType: "upgrade", category: "any", unlockScope: "chassis", cost: 3, designSpec: "최대 허용 중량 +30%, 보조무기 소켓 +1. 무거운 타 섀시 무장을 스트라이커에 얹는 변칙 빌드용." },
      { id: "str_spinup", name: "스핀업 가속 캐논", tier: "large", ring: 7, angleDeg: 132, nodeType: "module", category: "primary_weapon", unlockScope: "account", cost: 3, designSpec: "기존 모듈(spinup accelerator cannon) 계정 공용 해금. 발사 중 초당 에너지를 소모하며 연사 속도가 점차 가속." }
    );

    trees.striker.edges.push(
      // Start -> Ring 1
      { from: "start_striker", to: "str_s_shield1" },
      { from: "start_striker", to: "str_s_regen1" },
      { from: "start_striker", to: "str_s_brake1" },

      // Ring 1 -> Ring 2
      { from: "str_s_shield1", to: "str_railgun" },
      { from: "str_s_regen1", to: "str_vector" },
      { from: "str_s_brake1", to: "str_ion" },

      // Ring 2 -> Ring 3 (branches into Medium Rig + Small Stat)
      { from: "str_railgun", to: "str_rig_pierce" },
      { from: "str_railgun", to: "str_s_weight1" },
      { from: "str_vector", to: "str_rig_pulse_boost" },
      { from: "str_vector", to: "str_s_armor1" },
      { from: "str_ion", to: "str_rig_drift" },
      { from: "str_ion", to: "str_s_weight2" },

      // Ring 3 -> Ring 4 (Medium Rig leads to next Large Module)
      { from: "str_rig_pierce", to: "str_burst_gen" },
      { from: "str_rig_pulse_boost", to: "str_barrier_coil" },
      { from: "str_rig_drift", to: "str_phase_evade" },

      // Ring 4 -> Ring 5
      { from: "str_burst_gen", to: "str_rig_burst_shot" },
      { from: "str_burst_gen", to: "str_s_turn1" },
      { from: "str_barrier_coil", to: "str_rig_boost_shield" },
      { from: "str_barrier_coil", to: "str_s_shield2" },
      { from: "str_phase_evade", to: "str_rig_speed_evade" },
      { from: "str_phase_evade", to: "str_s_brake2" },

      // ANDx2 Convergence 1: barrier_coil + phase_evade -> rule_reroll
      { from: "str_barrier_coil", to: "str_rule_reroll" },
      { from: "str_phase_evade", to: "str_rule_reroll" },

      // Ring 5 -> Ring 6
      { from: "str_rig_burst_shot", to: "str_slingshot" },
      { from: "str_rig_boost_shield", to: "str_phase_shift" },
      { from: "str_rig_speed_evade", to: "str_kinetic_dynamo" },

      // Ring 6 -> Ring 7
      { from: "str_slingshot", to: "str_rig_doppler" },
      { from: "str_phase_shift", to: "str_rig_quantum_leap" },
      { from: "str_kinetic_dynamo", to: "str_rig_regen_brake" },

      // ANDx2 Convergence 2: slingshot + phase_shift -> phase_railgun
      { from: "str_slingshot", to: "str_phase_railgun" },
      { from: "str_phase_shift", to: "str_phase_railgun" },

      // ANDx2 Convergence 3: phase_shift + kinetic_dynamo -> flex_slot
      { from: "str_phase_shift", to: "str_flex_slot" },
      { from: "str_kinetic_dynamo", to: "str_flex_slot" },

      // Ring 7 -> Ring 8
      { from: "str_rig_doppler", to: "str_ricochet" },
      { from: "str_rig_quantum_leap", to: "str_counter_flare" },
      { from: "str_rig_regen_brake", to: "str_spinup" },
      { from: "str_phase_railgun", to: "str_s_armor2" },
      { from: "str_flex_slot", to: "str_s_weight3" },

      // Ring 8 -> Ring 9 (Exclusive Frame Mods)
      { from: "str_s_armor2", to: "str_ex_ultralight" },
      { from: "str_s_weight3", to: "str_ex_interceptor" }
    );

    return {
      version: 2,
      activeChassisId: "striker",
      chassisList,
      trees,
    };
  }

  // State
  let project = loadProject();
  let mode = "edit"; // "edit" | "sim"
  let activeTool = "select"; // "select" | "connect" | "small" | "medium" | "large"
  // Free angle placement along concentric rings (no angular snap)
  let showSpokeGuides = false; // Invisible 30° paths by default (toggleable)
  let selectedNodeId = null;
  let selectedEdgeIndex = null;
  let connectFromId = null;

  // Camera
  const cam = { x: 0, y: 120, zoom: 0.92 };
  let isPanning = false;
  let panStart = { x: 0, y: 0, cx: 0, cy: 0 };
  let draggingNode = null;
  let dragMoved = false;
  let shiftConnectSource = null;
  let mouseWorld = { x: 0, y: 0 };
  let spaceDown = false;

  // Undo/Redo
  let undoStack = [];
  let redoStack = [];

  // Simulation state per active chassis
  let simUnlocked = new Set();

  // Modal state
  let currentExportFormat = "md";
  let editingChassisId = null;
  let confirmCallback = null;

  // DOM refs
  const canvas = document.getElementById("treeCanvas");
  const ctx = canvas.getContext("2d");

  function loadProject() {
    try {
      const raw = localStorage.getItem(STORAGE_KEY);
      if (raw) {
        const parsed = JSON.parse(raw);
        if (parsed && parsed.chassisList && parsed.trees && parsed.chassisList.length > 0) {
          return migrateProject(parsed);
        }
      }
    } catch (e) {}
    return createDefaultProject();
  }

  function saveProject() {
    try {
      localStorage.setItem(STORAGE_KEY, JSON.stringify(project));
    } catch (e) {}
  }

  function pushHistory() {
    undoStack.push(JSON.stringify(project));
    if (undoStack.length > MAX_HISTORY) undoStack.shift();
    redoStack = [];
  }

  function getActiveChassis() {
    return project.chassisList.find(c => c.id === project.activeChassisId) || project.chassisList[0];
  }

  function getTree() {
    const ch = getActiveChassis();
    if (!project.trees[ch.id]) {
      project.trees[ch.id] = {
        nodes: [{ id: "start_" + ch.id, name: ch.name, tier: "start", ring: 0, angleDeg: 0, nodeType: "upgrade", category: "any", unlockScope: "chassis", cost: 0, designSpec: ch.description || "" }],
        edges: [],
      };
    }
    return project.trees[ch.id];
  }

  function getNodeById(id) {
    return getTree().nodes.find(n => n.id === id) || null;
  }

  // Polar helpers
  function normDeg(deg) {
    let d = deg % 360;
    if (d < 0) d += 360;
    return d;
  }

  function shortestDeltaDeg(fromDeg, toDeg) {
    let d = normDeg(toDeg) - normDeg(fromDeg);
    if (d > 180) d -= 360;
    if (d < -180) d += 360;
    return d;
  }

  function nodePos(node) {
    if (!node || node.ring === 0) return { x: 0, y: 0 };
    const r = node.ring * RING_STEP;
    const rad = (node.angleDeg * Math.PI) / 180;
    return { x: Math.cos(rad) * r, y: Math.sin(rad) * r };
  }

  function worldToPolarSnap(wx, wy) {
    const dist = Math.hypot(wx, wy);
    let ring = Math.round(dist / RING_STEP);
    ring = Math.max(1, Math.min(MAX_RINGS, ring));
    const deg = normDeg(Math.round(((Math.atan2(wy, wx) * 180) / Math.PI) * 10) / 10);
    return { ring, angleDeg: deg };
  }

  /**
   * Core orbital routing rule:
   * - Same ring: shortest concentric circular arc.
   * - Different rings: Prioritize heading outward FIRST, ONLY via a 30° radial spoke!
   *   1. Pick the first 30° spoke encountered along the shorter arc from fromNode toward toNode
   *      (if none strictly between them, pick the 30° spoke nearest to fromNode, breaking ties toward toNode).
   *   2. If from.ring === 0 (center): radial straight out along the 30° spoke nearest to to.angleDeg, then arc on to.ring.
   *   3. Otherwise: arc on from.ring to spoke S -> radial straight along spoke S to to.ring -> arc on to.ring from S to to.angleDeg.
   */
  function pickRadialSpoke(fromNode, toNode) {
    if (fromNode.ring === 0) {
      return normDeg(Math.round(toNode.angleDeg / SPOKE_STEP) * SPOKE_STEP);
    }
    if (toNode.ring === 0) {
      return normDeg(Math.round(fromNode.angleDeg / SPOKE_STEP) * SPOKE_STEP);
    }

    const a1 = normDeg(fromNode.angleDeg);
    const a2 = normDeg(toNode.angleDeg);
    const delta = shortestDeltaDeg(a1, a2);

    // If fromNode is already on a 30° spoke, head outward immediately!
    if (Math.abs(a1 % SPOKE_STEP) < 0.001 || Math.abs(SPOKE_STEP - (a1 % SPOKE_STEP)) < 0.001) {
      return normDeg(Math.round(a1 / SPOKE_STEP) * SPOKE_STEP);
    }

    // Check if any 30° spoke lies along the shorter arc from a1 to a2; pick the FIRST one from a1
    const candidates = [];
    for (let s = 0; s < 360; s += SPOKE_STEP) {
      const dFromA1 = shortestDeltaDeg(a1, s);
      if (delta > 0 && dFromA1 >= 0 && dFromA1 <= delta + 0.001) {
        candidates.push({ s, dist: dFromA1 });
      } else if (delta < 0 && dFromA1 <= 0 && dFromA1 >= delta - 0.001) {
        candidates.push({ s, dist: Math.abs(dFromA1) });
      }
    }
    if (candidates.length > 0) {
      candidates.sort((x, y) => x.dist - y.dist);
      return candidates[0].s;
    }

    // Otherwise pick the 30° spoke closest to a1 (breaking ties toward a2)
    const sLow = Math.floor(a1 / SPOKE_STEP) * SPOKE_STEP;
    const sHigh = normDeg(sLow + SPOKE_STEP);
    const dLow = Math.abs(shortestDeltaDeg(a1, sLow));
    const dHigh = Math.abs(shortestDeltaDeg(a1, sHigh));
    if (Math.abs(dLow - dHigh) < 0.001) {
      return Math.abs(shortestDeltaDeg(a2, sLow)) <= Math.abs(shortestDeltaDeg(a2, sHigh)) ? sLow : sHigh;
    }
    return dLow < dHigh ? sLow : sHigh;
  }

  // Samples an orbital edge into world polyline points for crisp rendering, hit-testing, and arrowheads
  function sampleEdgePoints(fromNode, toNode) {
    const pts = [];
    const pushArc = (radius, startDeg, endDeg) => {
      const d = shortestDeltaDeg(startDeg, endDeg);
      if (Math.abs(d) < 0.05 || radius <= 0) return;
      const steps = Math.max(4, Math.ceil(Math.abs(d) / 4));
      for (let i = 0; i <= steps; i++) {
        const deg = startDeg + (d * i) / steps;
        const rad = (deg * Math.PI) / 180;
        const p = { x: Math.cos(rad) * radius, y: Math.sin(rad) * radius };
        if (pts.length === 0 || Math.hypot(pts[pts.length - 1].x - p.x, pts[pts.length - 1].y - p.y) > 0.5) {
          pts.push(p);
        }
      }
    };

    const pStart = nodePos(fromNode);
    const pEnd = nodePos(toNode);
    pts.push(pStart);

    if (fromNode.ring === toNode.ring) {
      pushArc(fromNode.ring * RING_STEP, fromNode.angleDeg, toNode.angleDeg);
      return { pts, spoke: null };
    }

    const spoke = pickRadialSpoke(fromNode, toNode);
    const rFrom = fromNode.ring * RING_STEP;
    const rTo = toNode.ring * RING_STEP;
    const spokeRad = (spoke * Math.PI) / 180;

    if (fromNode.ring > 0) {
      pushArc(rFrom, fromNode.angleDeg, spoke);
    }

    // Radial segment along 30° spoke
    pts.push({ x: Math.cos(spokeRad) * rFrom, y: Math.sin(spokeRad) * rFrom });
    pts.push({ x: Math.cos(spokeRad) * rTo, y: Math.sin(spokeRad) * rTo });

    if (toNode.ring > 0) {
      pushArc(rTo, spoke, toNode.angleDeg);
    }
    pts.push(pEnd);
    return { pts, spoke };
  }

  // Screen <-> World
  function screenToWorld(sx, sy) {
    const rect = canvas.getBoundingClientRect();
    const cx = rect.width / 2;
    const cy = rect.height / 2;
    return {
      x: (sx - cx) / cam.zoom + cam.x,
      y: (sy - cy) / cam.zoom + cam.y,
    };
  }

  function worldToScreen(wx, wy) {
    const rect = canvas.getBoundingClientRect();
    const cx = rect.width / 2;
    const cy = rect.height / 2;
    return {
      x: (wx - cam.x) * cam.zoom + cx,
      y: (wy - cam.y) * cam.zoom + cy,
    };
  }

  // Prerequisite & Simulation logic (ALL AND!)
  function getIncomingEdges(nodeId) {
    return getTree().edges.filter(e => e.to === nodeId);
  }

  function getOutgoingEdges(nodeId) {
    return getTree().edges.filter(e => e.from === nodeId);
  }

  function canUnlockInSim(node) {
    if (node.tier === "start") return true;
    if (simUnlocked.has(node.id)) return false;
    const incoming = getIncomingEdges(node.id);
    if (incoming.length === 0) return false;
    // ALL incoming edges must be unlocked (AND condition!)
    return incoming.every(e => simUnlocked.has(e.from));
  }

  function resetSim() {
    simUnlocked = new Set();
    const tree = getTree();
    tree.nodes.forEach(n => {
      if (n.tier === "start") simUnlocked.add(n.id);
    });
    updateStats();
    draw();
  }

  function toggleSimNode(node) {
    if (node.tier === "start") return;
    if (simUnlocked.has(node.id)) {
      // Cascade-remove dependents that lose a required AND prerequisite
      simUnlocked.delete(node.id);
      let changed = true;
      while (changed) {
        changed = false;
        for (const id of Array.from(simUnlocked)) {
          const n = getNodeById(id);
          if (!n || n.tier === "start") continue;
          const inc = getIncomingEdges(id);
          if (inc.length === 0 || !inc.every(e => simUnlocked.has(e.from))) {
            simUnlocked.delete(id);
            changed = true;
          }
        }
      }
      updateStats();
      draw();
      return;
    }
    if (canUnlockInSim(node)) {
      simUnlocked.add(node.id);
      updateStats();
      draw();
    } else {
      const inc = getIncomingEdges(node.id);
      const missing = inc.filter(e => !simUnlocked.has(e.from)).map(e => (getNodeById(e.from)?.name || e.from));
      if (inc.length === 0) {
        showToast("연결된 선행 노드가 없어 해금할 수 없습니다.");
      } else {
        showToast("AND 선행 조건 미충족: " + missing.join(", "));
      }
    }
  }

  // Drawing
  function resizeCanvas() {
    const rect = canvas.parentElement.getBoundingClientRect();
    const dpr = window.devicePixelRatio || 1;
    canvas.width = Math.max(1, Math.floor(rect.width * dpr));
    canvas.height = Math.max(1, Math.floor(rect.height * dpr));
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    draw();
  }

  function draw() {
    const rect = canvas.getBoundingClientRect();
    const w = rect.width;
    const h = rect.height;
    ctx.clearRect(0, 0, w, h);

    ctx.save();
    ctx.translate(w / 2, h / 2);
    ctx.scale(cam.zoom, cam.zoom);
    ctx.translate(-cam.x, -cam.y);

    const ch = getActiveChassis();
    const tree = getTree();

    // 1. Concentric rings
    for (let r = 1; r <= MAX_RINGS; r++) {
      const rad = r * RING_STEP;
      ctx.beginPath();
      ctx.arc(0, 0, rad, 0, Math.PI * 2);
      ctx.strokeStyle = r % 2 === 0 ? "rgba(69, 230, 255, 0.14)" : "rgba(142, 162, 198, 0.08)";
      ctx.lineWidth = r % 2 === 0 ? 1.2 / cam.zoom : 1 / cam.zoom;
      ctx.stroke();

      // Subtle ring index label at top
      ctx.fillStyle = "rgba(142, 162, 198, 0.35)";
      ctx.font = "11px JetBrains Mono, monospace";
      ctx.textAlign = "center";
      ctx.textBaseline = "bottom";
      ctx.fillText("R" + r, 0, -rad - 4);
    }

    // 2. Optional 30° invisible radial path guides
    if (showSpokeGuides) {
      const maxR = MAX_RINGS * RING_STEP;
      ctx.save();
      ctx.setLineDash([5 / cam.zoom, 6 / cam.zoom]);
      for (let deg = 0; deg < 360; deg += SPOKE_STEP) {
        const rad = (deg * Math.PI) / 180;
        ctx.beginPath();
        ctx.moveTo(0, 0);
        ctx.lineTo(Math.cos(rad) * maxR, Math.sin(rad) * maxR);
        ctx.strokeStyle = "rgba(69, 230, 255, 0.16)";
        ctx.lineWidth = 1 / cam.zoom;
        ctx.stroke();

        ctx.fillStyle = "rgba(69, 230, 255, 0.4)";
        ctx.font = "10px JetBrains Mono, monospace";
        ctx.textAlign = "center";
        ctx.textBaseline = "middle";
        ctx.fillText(deg + "°", Math.cos(rad) * (maxR + 18), Math.sin(rad) * (maxR + 18));
      }
      ctx.restore();
    }

    // 3. Edges (Concentric Arc + 30° Radial Outward Priority)
    tree.edges.forEach((edge, idx) => {
      const fromNode = getNodeById(edge.from);
      const toNode = getNodeById(edge.to);
      if (!fromNode || !toNode) return;
      const { pts } = sampleEdgePoints(fromNode, toNode);
      if (pts.length < 2) return;

      const isSelected = mode === "edit" && selectedEdgeIndex === idx;
      let stroke = "rgba(142, 162, 198, 0.42)";
      let lineW = 2.2;

      if (mode === "sim") {
        const fromOn = simUnlocked.has(fromNode.id);
        const toOn = simUnlocked.has(toNode.id);
        if (fromOn && toOn) {
          stroke = ch.color || "#45e6ff";
          lineW = 3.2;
        } else if (fromOn) {
          stroke = "rgba(255, 207, 84, 0.72)";
          lineW = 2.5;
        } else {
          stroke = "rgba(142, 162, 198, 0.18)";
          lineW = 1.6;
        }
      } else if (isSelected) {
        stroke = "#ffcf54";
        lineW = 3.6;
      } else if (selectedNodeId && (edge.from === selectedNodeId || edge.to === selectedNodeId)) {
        stroke = edge.to === selectedNodeId ? "#ffcf54" : "#45e6ff";
        lineW = 3;
      }

      ctx.beginPath();
      ctx.moveTo(pts[0].x, pts[0].y);
      for (let i = 1; i < pts.length; i++) ctx.lineTo(pts[i].x, pts[i].y);
      ctx.strokeStyle = stroke;
      ctx.lineWidth = lineW;
      ctx.lineJoin = "round";
      ctx.lineCap = "round";
      ctx.stroke();

      // Draw directional arrow right before target node boundary
      drawEdgeArrow(pts, toNode, stroke);
    });

    // 4. Draft connection preview (E mode or Shift+drag)
    const srcId = shiftConnectSource || connectFromId;
    if (mode === "edit" && srcId) {
      const srcNode = getNodeById(srcId);
      if (srcNode) {
        const polar = worldToPolarSnap(mouseWorld.x, mouseWorld.y);
        const ghost = { ring: polar.ring, angleDeg: polar.angleDeg };
        const { pts } = sampleEdgePoints(srcNode, ghost);
        ctx.save();
        ctx.setLineDash([6, 5]);
        ctx.beginPath();
        ctx.moveTo(pts[0].x, pts[0].y);
        for (let i = 1; i < pts.length; i++) ctx.lineTo(pts[i].x, pts[i].y);
        ctx.strokeStyle = "rgba(69, 230, 255, 0.8)";
        ctx.lineWidth = 2.2;
        ctx.stroke();
        ctx.restore();
      }
    }

    // 5. Nodes
    tree.nodes.forEach(node => {
      const p = nodePos(node);
      const meta = TIER_META[node.tier] || TIER_META.small;
      const r = meta.radius;
      const isSel = mode === "edit" && selectedNodeId === node.id;
      const incomingCount = getIncomingEdges(node.id).length;

      let fill = "#121b2e";
      let border = "#4e6a9c";
      let alpha = 1;

      if (node.tier === "start") {
        fill = "#132945";
        border = ch.color || "#45e6ff";
      } else if (node.nodeType === "module") {
        fill = "#1b1d35";
        border = "#45e6ff";
      } else if (node.nodeType === "rig") {
        fill = "#132533";
        border = "#44f5a8";
      } else if (node.nodeType === "upgrade") {
        fill = node.unlockScope === "account" ? "#262112" : "#121b2e";
        border = node.unlockScope === "account" ? "#ffcf54" : "#6c87b8";
      }

      if (mode === "sim") {
        const on = simUnlocked.has(node.id);
        const avail = canUnlockInSim(node);
        if (on) {
          fill = ch.color || "#45e6ff";
          border = "#ffffff";
        } else if (avail) {
          fill = "#242c1a";
          border = "#ffcf54";
        } else {
          alpha = 0.35;
        }
      }

      ctx.save();
      ctx.globalAlpha = alpha;

      // Selection glow
      if (isSel) {
        ctx.beginPath();
        ctx.arc(p.x, p.y, r + 7, 0, Math.PI * 2);
        ctx.strokeStyle = "rgba(255, 207, 84, 0.85)";
        ctx.lineWidth = 2.5;
        ctx.stroke();
      }

      // Shape by tier
      ctx.beginPath();
      if (node.tier === "start") {
        drawPolygon(p.x, p.y, r, 6, -Math.PI / 6);
      } else if (node.tier === "large") {
        drawPolygon(p.x, p.y, r, 8, Math.PI / 8);
      } else if (node.tier === "medium") {
        drawPolygon(p.x, p.y, r, 4, 0);
      } else {
        ctx.arc(p.x, p.y, r, 0, Math.PI * 2);
      }
      ctx.fillStyle = fill;
      ctx.fill();
      ctx.strokeStyle = isSel ? "#ffcf54" : border;
      ctx.lineWidth = node.tier === "large" || node.tier === "start" ? 2.5 : 1.8;
      ctx.stroke();

      // Inner icon/tier text
      ctx.fillStyle = mode === "sim" && simUnlocked.has(node.id) ? "#060912" : "#e6eefc";
      ctx.font = node.tier === "small" ? "600 10px Pretendard, sans-serif" : "700 11px Pretendard, sans-serif";
      ctx.textAlign = "center";
      ctx.textBaseline = "middle";
      ctx.fillText(node.tier === "start" ? ch.code : meta.label, p.x, p.y);

      // AND badge when >= 2 incoming edges
      if (incomingCount >= 2) {
        ctx.fillStyle = "#ffcf54";
        ctx.font = "700 9px JetBrains Mono, monospace";
        ctx.fillText("AND×" + incomingCount, p.x, p.y - r - 8);
      }

      // Node name label below
      ctx.fillStyle = "#e6eefc";
      ctx.font = node.tier === "small" ? "11px Pretendard, sans-serif" : "600 12px Pretendard, sans-serif";
      ctx.textAlign = "center";
      ctx.textBaseline = "top";
      ctx.fillText(node.name || node.id, p.x, p.y + r + 5);

      ctx.restore();
    });

    ctx.restore();
  }

  function drawPolygon(cx, cy, r, sides, rot) {
    for (let i = 0; i < sides; i++) {
      const a = rot + (i * Math.PI * 2) / sides;
      const x = cx + Math.cos(a) * r;
      const y = cy + Math.sin(a) * r;
      if (i === 0) ctx.moveTo(x, y);
      else ctx.lineTo(x, y);
    }
    ctx.closePath();
  }

  function drawEdgeArrow(pts, toNode, color) {
    const meta = TIER_META[toNode.tier] || TIER_META.small;
    const targetPos = nodePos(toNode);
    const stopDist = meta.radius + 7;

    // Walk backward from end of polyline to place arrowhead just outside target node
    let tip = pts[pts.length - 1];
    let prev = pts[pts.length - 2];
    for (let i = pts.length - 1; i > 0; i--) {
      const d = Math.hypot(pts[i].x - targetPos.x, pts[i].y - targetPos.y);
      if (d >= stopDist) {
        tip = pts[i];
        prev = pts[i - 1] || pts[i];
        break;
      }
    }
    const angle = Math.atan2(tip.y - prev.y, tip.x - prev.x);
    const len = 9;
    ctx.beginPath();
    ctx.moveTo(tip.x, tip.y);
    ctx.lineTo(tip.x - len * Math.cos(angle - 0.42), tip.y - len * Math.sin(angle - 0.42));
    ctx.lineTo(tip.x - len * Math.cos(angle + 0.42), tip.y - len * Math.sin(angle + 0.42));
    ctx.closePath();
    ctx.fillStyle = color;
    ctx.fill();
  }

  // Hit testing
  function hitTestNode(wx, wy) {
    const nodes = getTree().nodes;
    for (let i = nodes.length - 1; i >= 0; i--) {
      const n = nodes[i];
      const p = nodePos(n);
      const r = (TIER_META[n.tier] || TIER_META.small).radius + 5;
      if (Math.hypot(wx - p.x, wy - p.y) <= r) return n;
    }
    return null;
  }

  function distToSeg(px, py, x1, y1, x2, y2) {
    const dx = x2 - x1;
    const dy = y2 - y1;
    const len2 = dx * dx + dy * dy;
    if (len2 === 0) return Math.hypot(px - x1, py - y1);
    let t = ((px - x1) * dx + (py - y1) * dy) / len2;
    t = Math.max(0, Math.min(1, t));
    return Math.hypot(px - (x1 + t * dx), py - (y1 + t * dy));
  }

  function hitTestEdge(wx, wy) {
    const edges = getTree().edges;
    const tol = 8 / cam.zoom;
    for (let i = edges.length - 1; i >= 0; i--) {
      const f = getNodeById(edges[i].from);
      const t = getNodeById(edges[i].to);
      if (!f || !t) continue;
      const { pts } = sampleEdgePoints(f, t);
      for (let j = 0; j < pts.length - 1; j++) {
        if (distToSeg(wx, wy, pts[j].x, pts[j].y, pts[j + 1].x, pts[j + 1].y) <= tol) {
          return i;
        }
      }
    }
    return null;
  }

  // Mutations
  function addNodeAt(tier, ring, angleDeg) {
    pushHistory();
    const tree = getTree();
    const ch = getActiveChassis();
    const prefix = ch.id.slice(0, 3) + "_" + tier[0];
    let num = tree.nodes.length;
    let id = prefix + num;
    while (tree.nodes.some(n => n.id === id)) {
      num++;
      id = prefix + num;
    }
    const defaultType = tier === "large" ? "module" : tier === "medium" ? "rig" : "upgrade";
    const defaultScope = tier === "small" ? "chassis" : "account";
    const defaultName = tier === "large" ? "새 모듈" : tier === "medium" ? "새 리그" : "새 강화";
    const node = {
      id,
      name: defaultName,
      tier,
      ring: Math.max(1, Math.min(MAX_RINGS, ring)),
      angleDeg: normDeg(angleDeg),
      nodeType: defaultType,
      category: "any",
      unlockScope: defaultScope,
      cost: TIER_META[tier].defaultCost,
      designSpec: "",
    };
    tree.nodes.push(node);
    selectedNodeId = node.id;
    selectedEdgeIndex = null;
    saveProject();
    refreshAll();
    return node;
  }

  function toggleDirectedEdge(fromId, toId) {
    if (!fromId || !toId || fromId === toId) return;
    const target = getNodeById(toId);
    if (target && target.tier === "start") {
      showToast("중심 스타팅 노드를 후행 대상으로 연결할 수 없습니다.");
      return;
    }
    const tree = getTree();
    const existingIdx = tree.edges.findIndex(e => e.from === fromId && e.to === toId);
    pushHistory();
    if (existingIdx >= 0) {
      tree.edges.splice(existingIdx, 1);
      showToast("연결선을 해제했습니다.");
    } else {
      // Remove reverse if exists to prevent trivial 2-cycle
      const revIdx = tree.edges.findIndex(e => e.from === toId && e.to === fromId);
      if (revIdx >= 0) tree.edges.splice(revIdx, 1);
      tree.edges.push({ from: fromId, to: toId });
      const incCount = getIncomingEdges(toId).length;
      showToast(incCount >= 2 ? `연결 완료 (AND 선행 조건 ${incCount}개)` : "선행 연결 완료");
    }
    saveProject();
    refreshAll();
  }

  function deleteSelected() {
    const tree = getTree();
    if (selectedNodeId) {
      const n = getNodeById(selectedNodeId);
      if (!n || n.tier === "start") {
        showToast("중심 스타팅 노드는 삭제할 수 없습니다.");
        return;
      }
      pushHistory();
      tree.nodes = tree.nodes.filter(x => x.id !== selectedNodeId);
      tree.edges = tree.edges.filter(e => e.from !== selectedNodeId && e.to !== selectedNodeId);
      selectedNodeId = null;
      saveProject();
      refreshAll();
      showToast("노드를 삭제했습니다.");
    } else if (selectedEdgeIndex !== null) {
      pushHistory();
      tree.edges.splice(selectedEdgeIndex, 1);
      selectedEdgeIndex = null;
      saveProject();
      refreshAll();
      showToast("연결선을 삭제했습니다.");
    }
  }

  // UI Sync
  function refreshChassisDropdown() {
    const sel = document.getElementById("chassisSelect");
    sel.replaceChildren();
    project.chassisList.forEach(ch => {
      const opt = document.createElement("option");
      opt.value = ch.id;
      opt.textContent = `${ch.code} · ${ch.name}`;
      if (ch.id === project.activeChassisId) opt.selected = true;
      sel.appendChild(opt);
    });
    const active = getActiveChassis();
    document.getElementById("chassisDot").style.background = active.color || "#45e6ff";
  }

  function updateStats() {
    const tree = getTree();
    let s = 0, m = 0, l = 0, cost = 0, andCount = 0;
    tree.nodes.forEach(n => {
      if (n.tier === "small") s++;
      else if (n.tier === "medium") m++;
      else if (n.tier === "large") l++;
      cost += Number(n.cost) || 0;
      if (getIncomingEdges(n.id).length >= 2) andCount++;
    });
    document.getElementById("cntSmall").textContent = s;
    document.getElementById("cntMed").textContent = m;
    document.getElementById("cntLarge").textContent = l;
    document.getElementById("cntEdges").textContent = tree.edges.length;
    document.getElementById("cntAnd").textContent = andCount;
    document.getElementById("cntCost").textContent = cost;

    if (mode === "sim") {
      let spent = 0, avail = 0;
      tree.nodes.forEach(n => {
        if (simUnlocked.has(n.id)) spent += Number(n.cost) || 0;
        else if (canUnlockInSim(n)) avail++;
      });
      document.getElementById("simSpent").textContent = spent;
      document.getElementById("simUnlocked").textContent = simUnlocked.size;
      document.getElementById("simAvail").textContent = avail;
    }
  }

  function refreshInspector() {
    const emptyEl = document.getElementById("inspectorEmpty");
    const nodeEl = document.getElementById("nodeInspector");
    const edgeEl = document.getElementById("edgeInspector");

    emptyEl.classList.add("hidden");
    nodeEl.classList.add("hidden");
    edgeEl.classList.add("hidden");

    if (selectedNodeId) {
      const n = getNodeById(selectedNodeId);
      if (!n) { emptyEl.classList.remove("hidden"); return; }
      nodeEl.classList.remove("hidden");
      const isStart = n.tier === "start";
      document.getElementById("inspHeader").textContent = isStart ? "섀시 스타팅 노드" : "노드 속성";
      document.getElementById("btnDeleteNode").classList.toggle("hidden", isStart);

      document.getElementById("inpId").value = n.id;
      document.getElementById("inpId").disabled = isStart;
      document.getElementById("inpTier").value = isStart ? "large" : n.tier;
      document.getElementById("inpTier").disabled = isStart;
      document.getElementById("inpName").value = n.name || "";
      document.getElementById("inpRing").value = n.ring;
      document.getElementById("inpRing").disabled = isStart;
      document.getElementById("inpAngle").value = n.angleDeg;
      document.getElementById("inpAngle").disabled = isStart;
      const normType = isStart ? "upgrade" : normalizeNodeType(n.nodeType, n.tier);
      document.getElementById("inpNodeType").value = normType;
      document.getElementById("inpNodeType").disabled = isStart;
      document.getElementById("inpCategory").value = normType === "upgrade" ? "any" : (n.category || "any");
      document.getElementById("inpCategory").disabled = isStart || normType === "upgrade";
      document.getElementById("fieldCategory").classList.toggle("hidden", isStart || normType === "upgrade");
      document.getElementById("inpScope").value = n.unlockScope || "chassis";
      document.getElementById("inpScope").disabled = isStart;
      document.getElementById("inpCost").value = n.cost ?? 0;
      document.getElementById("inpCost").disabled = isStart;
      const hideTargets = isStart || normType === "upgrade";
      document.getElementById("fieldUnlockTargets").classList.toggle("hidden", hideTargets);
      document.getElementById("inpUnlockTargets").disabled = hideTargets;
      document.getElementById("inpUnlockTargets").value = Array.isArray(n.unlockTargets) ? n.unlockTargets.join(", ") : "";
      document.getElementById("inpSpec").value = n.designSpec || "";

      // Prerequisites (ALL AND)
      const inc = getIncomingEdges(n.id);
      const badge = document.getElementById("prereqLogicBadge");
      badge.textContent = inc.length >= 2 ? `모두 충족 필요 (AND ×${inc.length})` : "단일 선행";
      const pList = document.getElementById("prereqList");
      pList.replaceChildren();
      if (inc.length === 0) {
        pList.innerHTML = `<div style="font-size:11px;color:var(--text-muted);">${isStart ? "중심 시작 노드입니다." : "선행 연결 없음 (Shift+드래그로 연결)"}</div>`;
      } else {
        inc.forEach(e => {
          const pn = getNodeById(e.from);
          const row = document.createElement("div");
          row.className = "prereq-item";
          row.innerHTML = `<span class="prereq-name" title="클릭해 이동">${pn ? pn.name : e.from}</span>`;
          const delBtn = document.createElement("button");
          delBtn.className = "mini-btn";
          delBtn.textContent = "해제";
          delBtn.addEventListener("click", () => toggleDirectedEdge(e.from, e.to));
          row.querySelector(".prereq-name").addEventListener("click", () => { selectedNodeId = e.from; refreshInspector(); draw(); });
          row.appendChild(delBtn);
          pList.appendChild(row);
        });
      }

      // Outgoing
      const out = getOutgoingEdges(n.id);
      const cList = document.getElementById("childList");
      cList.replaceChildren();
      if (out.length === 0) {
        cList.innerHTML = `<div style="font-size:11px;color:var(--text-muted);">후행 연결 없음</div>`;
      } else {
        out.forEach(e => {
          const cn = getNodeById(e.to);
          const row = document.createElement("div");
          row.className = "prereq-item";
          row.innerHTML = `<span class="prereq-name">${cn ? cn.name : e.to}</span>`;
          const delBtn = document.createElement("button");
          delBtn.className = "mini-btn";
          delBtn.textContent = "해제";
          delBtn.addEventListener("click", () => toggleDirectedEdge(e.from, e.to));
          row.querySelector(".prereq-name").addEventListener("click", () => { selectedNodeId = e.to; refreshInspector(); draw(); });
          row.appendChild(delBtn);
          cList.appendChild(row);
        });
      }
      return;
    }

    if (selectedEdgeIndex !== null) {
      const edge = getTree().edges[selectedEdgeIndex];
      if (!edge) { emptyEl.classList.remove("hidden"); return; }
      edgeEl.classList.remove("hidden");
      const f = getNodeById(edge.from);
      const t = getNodeById(edge.to);
      document.getElementById("edgeSummary").textContent = `${f ? f.name : edge.from}  →  ${t ? t.name : edge.to}`;
      const { spoke } = sampleEdgePoints(f, t);
      document.getElementById("edgeRouteInfo").textContent =
        spoke === null
          ? `동일 동심원(R${f.ring}) 호 경로로 연결됩니다.`
          : `R${f.ring} → R${t.ring} 이동 시 ${spoke}° 방사선 경로를 최우선으로 타고 연결됩니다.`;
      return;
    }

    emptyEl.classList.remove("hidden");
  }

  function refreshAll() {
    refreshChassisDropdown();
    updateStats();
    refreshInspector();
    draw();
  }

  function fitView() {
    const tree = getTree();
    let minX = -220, maxX = 220, minY = -220, maxY = 220;
    tree.nodes.forEach(n => {
      const p = nodePos(n);
      minX = Math.min(minX, p.x - 80);
      maxX = Math.max(maxX, p.x + 80);
      minY = Math.min(minY, p.y - 80);
      maxY = Math.max(maxY, p.y + 80);
    });
    const rect = canvas.getBoundingClientRect();
    const spanX = Math.max(200, maxX - minX);
    const spanY = Math.max(200, maxY - minY);
    cam.x = (minX + maxX) / 2;
    cam.y = (minY + maxY) / 2;
    cam.zoom = Math.max(0.25, Math.min(1.6, Math.min(rect.width / spanX, rect.height / spanY) * 0.86));
    document.getElementById("hudZoom").textContent = Math.round(cam.zoom * 100) + "%";
    draw();
  }

  // Export generators
  function generateMarkdownGuide(scope) {
    const targets = scope === "all" ? project.chassisList : [getActiveChassis()];
    const lines = [];
    lines.push("# SpaceGladiator 테크트리 AI 구현 가이드");
    lines.push("");
    lines.push("## 공통 구현 규칙");
    lines.push("- **동심원 좌표:** 중심 `(Ring 0)`은 섀시 스타팅 노드이며, 모든 해금 노드는 `Ring 1~10` 동심원 위에 배치된다.");
    lines.push("- **연결선 경로:** 같은 링은 동심원 호, 다른 링은 `30°` 단위 방사선 경로를 최우선으로 타고 바깥 동심원으로 이동한다.");
    lines.push("- **해금 조건 (AND):** 어떤 노드로 들어오는 선행 연결선이 2개 이상일 경우, **모든 선행 노드를 해금(ALL AND)**해야 해당 노드를 해금할 수 있다.");
    lines.push("");

    targets.forEach(ch => {
      const tree = project.trees[ch.id] || { nodes: [], edges: [] };
      lines.push(`## [${ch.code}] ${ch.name}`);
      if (ch.description) lines.push(`> ${ch.description}`);
      lines.push("");
      const sorted = [...tree.nodes].sort((a, b) => a.ring - b.ring || a.angleDeg - b.angleDeg);
      sorted.forEach(n => {
        if (n.tier === "start") return;
        const inc = tree.edges.filter(e => e.to === n.id).map(e => e.from);
        const logic = inc.length >= 2 ? `ALL AND (${inc.join(" + ")})` : (inc[0] || "없음");
        const tierKo = n.tier === "large" ? "대형" : n.tier === "medium" ? "중형" : "소형";
        const scopeKo = n.unlockScope === "account" ? "계정 공용" : "섀시 귀속";
        const typeKo = NODE_TYPE_LABELS[n.nodeType] || n.nodeType;
        const catPart = n.nodeType === "upgrade" ? "" : ` | **카테고리:** ${CAT_LABELS[n.category] || n.category}`;
        lines.push(`### \`${n.id}\` — ${n.name} (${tierKo} · R${n.ring} / ${Math.round(n.angleDeg)}°)`);
        lines.push(`- **분류:** ${typeKo}${catPart} | **귀속:** ${scopeKo} | **비용:** ${n.cost}`);
        lines.push(`- **선행 조건:** ${logic}`);
        if (n.nodeType !== "upgrade" && Array.isArray(n.unlockTargets) && n.unlockTargets.length > 0) {
          lines.push(`- **해금 대상 ID:** ${n.unlockTargets.join(", ")}`);
        }
        lines.push(`- **구현 명세:** ${n.designSpec ? n.designSpec.replace(/\n/g, " ") : "(미작성)"}`);
        lines.push("");
      });
    });
    return lines.join("\n");
  }

  function luaStr(s) {
    return '"' + String(s || "").replace(/\\/g, "\\\\").replace(/"/g, '\\"').replace(/\n/g, "\\n") + '"';
  }

  function generateLuaExport(scope) {
    const targets = scope === "all" ? project.chassisList : [getActiveChassis()];
    const out = [];
    out.push("-- Generated by SpaceGladiator Concentric Tech Tree Editor v2");
    out.push("-- Multi-parent edges enforce ALL-AND prerequisite logic.");
    out.push("local TechTreeData = {}");
    out.push("");
    out.push("TechTreeData.RING_STEP = " + RING_STEP);
    out.push("TechTreeData.SPOKE_STEP_DEG = " + SPOKE_STEP);
    out.push("TechTreeData.trees = {");
    targets.forEach(ch => {
      const tree = project.trees[ch.id] || { nodes: [], edges: [] };
      out.push(`    [${luaStr(ch.id)}] = {`);
      out.push(`        code = ${luaStr(ch.code)},`);
      out.push(`        name = ${luaStr(ch.name)},`);
      out.push(`        color = ${luaStr(ch.color)},`);
      out.push(`        nodes = {`);
      tree.nodes.forEach(n => {
        const p = nodePos(n);
        const prereqs = tree.edges.filter(e => e.to === n.id).map(e => luaStr(e.from)).join(", ");
        out.push("            {");
        out.push(`                id = ${luaStr(n.id)},`);
        out.push(`                name = ${luaStr(n.name)},`);
        out.push(`                tier = ${luaStr(n.tier)},`);
        out.push(`                ring = ${n.ring},`);
        out.push(`                angleDeg = ${Math.round(n.angleDeg)},`);
        out.push(`                x = ${Math.round(p.x)},`);
        out.push(`                y = ${Math.round(p.y)},`);
        out.push(`                nodeType = ${luaStr(n.nodeType)},`);
        out.push(`                category = ${luaStr(n.nodeType === "upgrade" ? "any" : n.category)},`);
        out.push(`                unlockScope = ${luaStr(n.unlockScope)},`);
        out.push(`                cost = ${Number(n.cost) || 0},`);
        out.push(`                unlockLogic = "AND",`);
        out.push(`                prerequisites = { ${prereqs} },`);
        const uTargets = Array.isArray(n.unlockTargets)
          ? n.unlockTargets.map(t => String(t).trim()).filter(Boolean)
          : [];
        if (n.nodeType !== "upgrade" && uTargets.length > 0) {
          out.push(`                unlockTargets = { ${uTargets.map(t => luaStr(t)).join(", ")} },`);
        }
        out.push(`                designSpec = ${luaStr(n.designSpec)},`);
        out.push("            },");
      });
      out.push("        },");
      out.push("        edges = {");
      tree.edges.forEach(e => {
        out.push(`            { from = ${luaStr(e.from)}, to = ${luaStr(e.to)} },`);
      });
      out.push("        },");
      out.push("    },");
    });
    out.push("}");
    out.push("");
    out.push("return TechTreeData");
    return out.join("\n");
  }

  // Toast & Confirm helpers
  let toastTimer = null;
  function showToast(msg) {
    const t = document.getElementById("toast");
    t.textContent = msg;
    t.classList.add("show");
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => t.classList.remove("show"), 2400);
  }

  function openConfirm(title, message, onOk) {
    document.getElementById("confirmTitle").textContent = title;
    document.getElementById("confirmMessage").textContent = message;
    confirmCallback = onOk;
    document.getElementById("confirmModal").classList.remove("hidden");
  }

  // Event bindings — Topbar
  document.getElementById("chassisSelect").addEventListener("change", e => {
    project.activeChassisId = e.target.value;
    selectedNodeId = null;
    selectedEdgeIndex = null;
    connectFromId = null;
    saveProject();
    if (mode === "sim") resetSim();
    refreshAll();
    fitView();
  });

  document.getElementById("btnModeEdit").addEventListener("click", () => setMode("edit"));
  document.getElementById("btnModeSim").addEventListener("click", () => setMode("sim"));

  function setMode(m) {
    mode = m;
    document.getElementById("btnModeEdit").classList.toggle("active", m === "edit");
    document.getElementById("btnModeSim").classList.toggle("active", m === "sim");
    document.getElementById("editToolsBlock").style.display = m === "edit" ? "flex" : "none";
    document.getElementById("simStatsBlock").style.display = m === "sim" ? "flex" : "none";
    document.getElementById("simBanner").classList.toggle("hidden", m !== "sim");
    connectFromId = null;
    if (m === "sim") resetSim();
    draw();
  }

  document.getElementById("btnSimReset").addEventListener("click", resetSim);
  document.getElementById("btnSimResetTop").addEventListener("click", resetSim);

  document.getElementById("btnToggleLeft").addEventListener("click", () => {
    document.getElementById("leftPanel").classList.toggle("hidden");
    resizeCanvas();
  });
  document.getElementById("btnToggleRight").addEventListener("click", () => {
    document.getElementById("rightPanel").classList.toggle("hidden");
    resizeCanvas();
  });

  document.getElementById("btnToggleSpokes").addEventListener("click", () => {
    showSpokeGuides = !showSpokeGuides;
    document.getElementById("btnToggleSpokes").classList.toggle("active", showSpokeGuides);
    draw();
  });

  document.getElementById("btnFitView").addEventListener("click", fitView);

  document.getElementById("btnUndo").addEventListener("click", () => {
    if (undoStack.length === 0) return;
    redoStack.push(JSON.stringify(project));
    project = JSON.parse(undoStack.pop());
    selectedNodeId = null;
    selectedEdgeIndex = null;
    saveProject();
    refreshAll();
  });

  document.getElementById("btnRedo").addEventListener("click", () => {
    if (redoStack.length === 0) return;
    undoStack.push(JSON.stringify(project));
    project = JSON.parse(redoStack.pop());
    selectedNodeId = null;
    selectedEdgeIndex = null;
    saveProject();
    refreshAll();
  });

  // Tool buttons
  document.querySelectorAll(".tool-btn[data-tool]").forEach(btn => {
    btn.addEventListener("click", () => setTool(btn.dataset.tool));
  });

  function setTool(t) {
    activeTool = t;
    connectFromId = null;
    document.querySelectorAll(".tool-btn[data-tool]").forEach(b => b.classList.toggle("active", b.dataset.tool === t));
    draw();
  }

  document.getElementById("btnClearChassisTree").addEventListener("click", () => {
    const ch = getActiveChassis();
    openConfirm("현재 섀시 트리 비우기", `[${ch.name}]의 스타팅 노드를 제외한 모든 노드와 연결선을 삭제할까요?`, () => {
      pushHistory();
      const tree = getTree();
      tree.nodes = tree.nodes.filter(n => n.tier === "start");
      tree.edges = [];
      selectedNodeId = null;
      selectedEdgeIndex = null;
      saveProject();
      refreshAll();
      showToast("트리를 초기화했습니다.");
    });
  });

  // Inspector live updates
  function bindNodeField(elId, fn) {
    document.getElementById(elId).addEventListener("input", () => {
      if (!selectedNodeId) return;
      const n = getNodeById(selectedNodeId);
      if (!n) return;
      fn(n, document.getElementById(elId).value);
      saveProject();
      updateStats();
      draw();
    });
  }

  bindNodeField("inpName", (n, v) => { n.name = v; });
  bindNodeField("inpTier", (n, v) => { if (n.tier !== "start") { n.tier = v; } });
  bindNodeField("inpRing", (n, v) => { if (n.tier !== "start") { n.ring = Math.max(1, Math.min(MAX_RINGS, parseInt(v, 10) || 1)); } });
  bindNodeField("inpAngle", (n, v) => { if (n.tier !== "start") { n.angleDeg = normDeg(parseFloat(v) || 0); } });
  bindNodeField("inpNodeType", (n, v) => {
    n.nodeType = v;
    if (v === "upgrade") {
      n.category = "any";
      document.getElementById("inpCategory").value = "any";
    }
    const hideCat = n.tier === "start" || v === "upgrade";
    document.getElementById("inpCategory").disabled = hideCat;
    document.getElementById("fieldCategory").classList.toggle("hidden", hideCat);
    document.getElementById("inpUnlockTargets").disabled = hideCat;
    document.getElementById("fieldUnlockTargets").classList.toggle("hidden", hideCat);
  });
  bindNodeField("inpCategory", (n, v) => { n.category = v; });
  bindNodeField("inpScope", (n, v) => { n.unlockScope = v; });
  bindNodeField("inpCost", (n, v) => { n.cost = Math.max(0, parseInt(v, 10) || 0); });
  bindNodeField("inpUnlockTargets", (n, v) => {
    n.unlockTargets = String(v || "").split(",").map(s => s.trim()).filter(Boolean);
  });
  bindNodeField("inpSpec", (n, v) => { n.designSpec = v; });

  document.getElementById("inpId").addEventListener("change", e => {
    if (!selectedNodeId) return;
    const n = getNodeById(selectedNodeId);
    if (!n || n.tier === "start") return;
    const nextId = e.target.value.trim().replace(/\s+/g, "_");
    if (!nextId || nextId === n.id) return;
    const tree = getTree();
    if (tree.nodes.some(x => x.id === nextId)) {
      showToast("이미 존재하는 노드 ID입니다.");
      e.target.value = n.id;
      return;
    }
    pushHistory();
    const oldId = n.id;
    n.id = nextId;
    tree.edges.forEach(ed => {
      if (ed.from === oldId) ed.from = nextId;
      if (ed.to === oldId) ed.to = nextId;
    });
    selectedNodeId = nextId;
    saveProject();
    refreshInspector();
    draw();
  });

  document.getElementById("btnDeleteNode").addEventListener("click", deleteSelected);
  document.getElementById("btnDeleteEdge").addEventListener("click", deleteSelected);
  document.getElementById("btnReverseEdge").addEventListener("click", () => {
    if (selectedEdgeIndex === null) return;
    const edge = getTree().edges[selectedEdgeIndex];
    if (!edge) return;
    const fromN = getNodeById(edge.from);
    if (fromN && fromN.tier === "start") {
      showToast("스타팅 노드는 선행 노드만 될 수 있습니다.");
      return;
    }
    pushHistory();
    const tmp = edge.from;
    edge.from = edge.to;
    edge.to = tmp;
    saveProject();
    refreshAll();
    showToast("연결선 방향을 반전했습니다.");
  });

  // Chassis Modal
  document.getElementById("btnAddChassis").addEventListener("click", () => {
    editingChassisId = null;
    document.getElementById("chassisModalTitle").textContent = "새 섀시 추가";
    document.getElementById("chCode").value = "CHS-0" + (project.chassisList.length + 1);
    document.getElementById("chName").value = "";
    document.getElementById("chColor").value = "#45e6ff";
    document.getElementById("chDesc").value = "";
    document.getElementById("btnDeleteChassis").classList.add("hidden");
    document.getElementById("chassisModal").classList.remove("hidden");
  });

  document.getElementById("btnEditChassis").addEventListener("click", () => {
    const ch = getActiveChassis();
    editingChassisId = ch.id;
    document.getElementById("chassisModalTitle").textContent = "섀시 설정";
    document.getElementById("chCode").value = ch.code;
    document.getElementById("chName").value = ch.name;
    document.getElementById("chColor").value = ch.color || "#45e6ff";
    document.getElementById("chDesc").value = ch.description || "";
    document.getElementById("btnDeleteChassis").classList.toggle("hidden", project.chassisList.length <= 1);
    document.getElementById("chassisModal").classList.remove("hidden");
  });

  document.getElementById("btnCloseChassisModal").addEventListener("click", () => {
    document.getElementById("chassisModal").classList.add("hidden");
  });

  document.getElementById("btnSaveChassis").addEventListener("click", () => {
    const code = document.getElementById("chCode").value.trim() || "CHS-00";
    const name = document.getElementById("chName").value.trim();
    const color = document.getElementById("chColor").value;
    const description = document.getElementById("chDesc").value.trim();
    if (!name) { showToast("섀시 이름을 입력하세요."); return; }
    pushHistory();
    if (editingChassisId) {
      const ch = project.chassisList.find(c => c.id === editingChassisId);
      if (ch) {
        ch.code = code;
        ch.name = name;
        ch.color = color;
        ch.description = description;
        const startNode = getTree().nodes.find(n => n.tier === "start");
        if (startNode) { startNode.name = name; startNode.designSpec = description; }
      }
    } else {
      const id = "ch_" + Date.now().toString(36);
      project.chassisList.push({ id, code, name, color, description });
      project.trees[id] = {
        nodes: [{ id: "start_" + id, name, tier: "start", ring: 0, angleDeg: 0, nodeType: "upgrade", category: "any", unlockScope: "chassis", cost: 0, designSpec: description }],
        edges: [],
      };
      project.activeChassisId = id;
      selectedNodeId = null;
      selectedEdgeIndex = null;
    }
    saveProject();
    document.getElementById("chassisModal").classList.add("hidden");
    refreshAll();
    fitView();
    showToast("섀시 정보를 저장했습니다.");
  });

  document.getElementById("btnDeleteChassis").addEventListener("click", () => {
    if (project.chassisList.length <= 1) return;
    const ch = getActiveChassis();
    document.getElementById("chassisModal").classList.add("hidden");
    openConfirm("섀시 삭제", `[${ch.name}] 섀시와 해당 테크트리를 모두 삭제할까요?`, () => {
      pushHistory();
      project.chassisList = project.chassisList.filter(c => c.id !== ch.id);
      delete project.trees[ch.id];
      project.activeChassisId = project.chassisList[0].id;
      selectedNodeId = null;
      selectedEdgeIndex = null;
      saveProject();
      refreshAll();
      fitView();
      showToast("섀시를 삭제했습니다.");
    });
  });

  // Confirm modal
  document.getElementById("btnConfirmCancel").addEventListener("click", () => {
    document.getElementById("confirmModal").classList.add("hidden");
    confirmCallback = null;
  });
  document.getElementById("btnConfirmOk").addEventListener("click", () => {
    document.getElementById("confirmModal").classList.add("hidden");
    if (confirmCallback) confirmCallback();
    confirmCallback = null;
  });

  // Export Modal & Import/Export
  function openExportModal(fmt) {
    currentExportFormat = fmt;
    document.getElementById("modalTitle").textContent =
      fmt === "md" ? "AI 에이전트 구현 가이드 (Markdown)" : "Lua 데이터 내보내기";
    updateExportPreview();
    document.getElementById("exportModal").classList.remove("hidden");
  }

  function updateExportPreview() {
    const scope = document.querySelector('input[name="exportScope"]:checked').value;
    document.getElementById("modalCode").value =
      currentExportFormat === "md" ? generateMarkdownGuide(scope) : generateLuaExport(scope);
  }

  document.querySelectorAll('input[name="exportScope"]').forEach(r => r.addEventListener("change", updateExportPreview));
  document.getElementById("btnExportLua").addEventListener("click", () => openExportModal("lua"));
  document.getElementById("btnCloseModal").addEventListener("click", () => document.getElementById("exportModal").classList.add("hidden"));

  document.getElementById("btnCopyModal").addEventListener("click", () => {
    const ta = document.getElementById("modalCode");
    if (navigator.clipboard && navigator.clipboard.writeText) {
      navigator.clipboard.writeText(ta.value).then(() => showToast("클립보드에 복사했습니다.")).catch(() => fallbackCopy(ta));
    } else {
      fallbackCopy(ta);
    }
  });

  function fallbackCopy(ta) {
    ta.select();
    try { document.execCommand("copy"); showToast("클립보드에 복사했습니다."); } catch (e) { showToast("복사에 실패했습니다."); }
  }

  document.getElementById("btnDownloadModal").addEventListener("click", () => {
    const text = document.getElementById("modalCode").value;
    const ch = getActiveChassis();
    const scope = document.querySelector('input[name="exportScope"]:checked').value;
    const fname = currentExportFormat === "md"
      ? `tech_tree_guide_${scope === "all" ? "all" : ch.id}.md`
      : `tech_tree_data_${scope === "all" ? "all" : ch.id}.lua`;
    downloadText(fname, text);
  });

  function buildExportJsonPayload() {
    const enrichedTrees = {};
    for (const ch of project.chassisList) {
      const t = project.trees[ch.id] || { nodes: [], edges: [] };
      enrichedTrees[ch.id] = {
        nodes: t.nodes.map(n => {
          const p = nodePos(n);
          const prereqs = t.edges.filter(e => e.to === n.id).map(e => e.from);
          return {
            ...n,
            x: Math.round(p.x * 10) / 10,
            y: Math.round(p.y * 10) / 10,
            unlockLogic: "AND",
            prerequisites: prereqs,
          };
        }),
        edges: t.edges.map(e => ({ from: e.from, to: e.to })),
      };
    }
    return {
      version: 2,
      ringStep: RING_STEP,
      radialSpokeStepDeg: SPOKE_STEP,
      multiParentRule: "ALL_AND",
      activeChassisId: project.activeChassisId,
      chassisList: project.chassisList,
      trees: enrichedTrees,
    };
  }
  document.getElementById("btnExportJson").addEventListener("click", () => {
    downloadText("spacegladiator_tech_trees_v2.json", JSON.stringify(buildExportJsonPayload(), null, 2));
    showToast("구현 가이드와 선행 조건(AND)이 포함된 JSON을 저장했습니다.");
  });

  function tokenizeLua(src) {
    const tokens = [];
    let i = 0;
    const len = src.length;
    const readLongBracket = startPos => {
      if (src[startPos] !== "[") return null;
      let j = startPos + 1;
      while (j < len && src[j] === "=") j++;
      if (j >= len || src[j] !== "[") return null;
      const eqCount = j - startPos - 1;
      const closeTag = "]" + "=".repeat(eqCount) + "]";
      let contentStart = j + 1;
      if (src[contentStart] === "\r" && src[contentStart + 1] === "\n") contentStart += 2;
      else if (src[contentStart] === "\n") contentStart += 1;
      const closeIdx = src.indexOf(closeTag, contentStart);
      if (closeIdx < 0) throw new Error("Unterminated Lua long bracket");
      return { text: src.slice(contentStart, closeIdx), nextPos: closeIdx + closeTag.length };
    };

    while (i < len) {
      const ch = src[i];
      if (/\s/.test(ch)) {
        i++;
        continue;
      }
      // Comments
      if (ch === "-" && src[i + 1] === "-") {
        const longComment = readLongBracket(i + 2);
        if (longComment) {
          i = longComment.nextPos;
        } else {
          i += 2;
          while (i < len && src[i] !== "\n") i++;
        }
        continue;
      }
      // Long string [[...]]
      if (ch === "[" && (src[i + 1] === "[" || src[i + 1] === "=")) {
        const longStr = readLongBracket(i);
        if (longStr) {
          tokens.push({ type: "string", value: longStr.text });
          i = longStr.nextPos;
          continue;
        }
      }
      // Quoted string
      if (ch === '"' || ch === "'") {
        const quote = ch;
        i++;
        let out = "";
        while (i < len && src[i] !== quote) {
          if (src[i] === "\\") {
            i++;
            const esc = src[i];
            if (esc === "n") out += "\n";
            else if (esc === "r") out += "\r";
            else if (esc === "t") out += "\t";
            else if (esc === "0") out += "\0";
            else if (esc === "\\" || esc === '"' || esc === "'") out += esc;
            else if (esc >= "0" && esc <= "9") {
              let digits = esc;
              while (digits.length < 3 && src[i + 1] >= "0" && src[i + 1] <= "9") {
                i++;
                digits += src[i];
              }
              out += String.fromCharCode(parseInt(digits, 10));
            } else {
              out += esc || "";
            }
          } else {
            out += src[i];
          }
          i++;
        }
        if (i >= len) throw new Error("Unterminated Lua string");
        i++;
        tokens.push({ type: "string", value: out });
        continue;
      }
      // Number
      if ((ch >= "0" && ch <= "9") || (ch === "." && src[i + 1] >= "0" && src[i + 1] <= "9")) {
        let j = i;
        while (j < len && /[0-9.]/.test(src[j])) j++;
        if (j < len && (src[j] === "e" || src[j] === "E")) {
          j++;
          if (src[j] === "+" || src[j] === "-") j++;
          while (j < len && /[0-9]/.test(src[j])) j++;
        }
        const num = Number(src.slice(i, j));
        if (!Number.isFinite(num)) throw new Error("Invalid Lua number");
        tokens.push({ type: "number", value: num });
        i = j;
        continue;
      }
      // Identifier / Keyword
      if (/[A-Za-z_]/.test(ch)) {
        let j = i + 1;
        while (j < len && /[A-Za-z0-9_]/.test(src[j])) j++;
        tokens.push({ type: "ident", value: src.slice(i, j) });
        i = j;
        continue;
      }
      // Punctuation
      if ("{}[]=,;.-".includes(ch)) {
        tokens.push({ type: "punct", value: ch });
        i++;
        continue;
      }
      throw new Error(`Unexpected Lua token '${ch}'`);
    }
    return tokens;
  }

  function parseTechTreeLua(luaText) {
    const tokens = tokenizeLua(String(luaText || ""));
    let pos = 0;

    const peek = (offset = 0) => tokens[pos + offset] || null;
    const next = () => tokens[pos++] || null;
    const isPunct = (tok, ch) => tok && tok.type === "punct" && tok.value === ch;
    const isIdent = (tok, name) => tok && tok.type === "ident" && tok.value === name;

    function parseValue() {
      const tok = peek();
      if (!tok) throw new Error("Unexpected end of Lua input");
      if (isPunct(tok, "{")) return parseTable();
      if (tok.type === "string" || tok.type === "number") {
        pos++;
        return tok.value;
      }
      if (isPunct(tok, "-")) {
        pos++;
        const numTok = next();
        if (!numTok || numTok.type !== "number") throw new Error("Expected number after '-'");
        return -numTok.value;
      }
      if (tok.type === "ident") {
        pos++;
        if (tok.value === "true") return true;
        if (tok.value === "false") return false;
        if (tok.value === "nil") return null;
        return tok.value;
      }
      throw new Error(`Unexpected token in Lua value: ${tok.value}`);
    }

    function parseTable() {
      const open = next();
      if (!isPunct(open, "{")) throw new Error("Expected '{'");
      const entries = [];

      while (peek() && !isPunct(peek(), "}")) {
        if (isPunct(peek(), "[")) {
          pos++;
          const key = parseValue();
          const closeBracket = next();
          if (!isPunct(closeBracket, "]")) throw new Error("Expected ']'");
          const eq = next();
          if (!isPunct(eq, "=")) throw new Error("Expected '=' after [key]");
          const val = parseValue();
          entries.push({ key: String(key), val, positional: false });
        } else if (peek().type === "ident" && isPunct(peek(1), "=")) {
          const key = next().value;
          pos++; // '='
          const val = parseValue();
          entries.push({ key, val, positional: false });
        } else {
          const val = parseValue();
          entries.push({ key: null, val, positional: true });
        }

        if (isPunct(peek(), ",") || isPunct(peek(), ";")) {
          pos++;
        } else if (!isPunct(peek(), "}")) {
          throw new Error("Expected ',', ';', or '}' in Lua table");
        }
      }

      const close = next();
      if (!isPunct(close, "}")) throw new Error("Expected '}'");

      if (entries.length === 0 || entries.every(e => e.positional)) {
        return entries.map(e => e.val);
      }
      const obj = {};
      let idx = 1;
      entries.forEach(e => {
        if (e.positional) {
          obj[String(idx++)] = e.val;
        } else {
          obj[e.key] = e.val;
        }
      });
      return obj;
    }

    const toArray = v => (Array.isArray(v) ? v : v && typeof v === "object" ? Object.values(v) : []);

    let parsedRingStep = RING_STEP;
    for (let i = 0; i < tokens.length - 2; i++) {
      if (isIdent(tokens[i], "RING_STEP") && isPunct(tokens[i + 1], "=") && tokens[i + 2].type === "number") {
        if (tokens[i + 2].value > 0) parsedRingStep = tokens[i + 2].value;
      }
    }

    let rawTrees = null;
    for (let i = 0; i < tokens.length - 3; i++) {
      if (isPunct(tokens[i], ".") && isIdent(tokens[i + 1], "trees") && isPunct(tokens[i + 2], "=") && isPunct(tokens[i + 3], "{")) {
        pos = i + 3;
        rawTrees = parseTable();
        break;
      }
    }

    if (!rawTrees) {
      for (let i = 0; i < tokens.length - 1; i++) {
        if (isIdent(tokens[i], "return")) {
          if (isPunct(tokens[i + 1], "{")) {
            pos = i + 1;
          } else if (tokens[i + 1] && tokens[i + 1].type === "ident") {
            const varName = tokens[i + 1].value;
            let foundPos = -1;
            for (let j = i - 1; j >= 0; j--) {
              if (isIdent(tokens[j], varName) && isPunct(tokens[j + 1], "=") && isPunct(tokens[j + 2], "{")) {
                foundPos = j + 2;
                break;
              }
            }
            if (foundPos < 0) continue;
            pos = foundPos;
          } else {
            continue;
          }
          const ret = parseTable();
          if (ret && !Array.isArray(ret)) {
            if (ret.trees && typeof ret.trees === "object" && !Array.isArray(ret.trees)) {
              rawTrees = ret.trees;
            } else if (Object.values(ret).some(v => v && typeof v === "object" && v.nodes)) {
              rawTrees = ret;
            }
          }
          break;
        }
      }
    }

    if (!rawTrees) {
      for (let i = 0; i < tokens.length - 2; i++) {
        if (isIdent(tokens[i], "trees") && isPunct(tokens[i + 1], "=") && isPunct(tokens[i + 2], "{")) {
          pos = i + 2;
          rawTrees = parseTable();
          break;
        }
      }
    }

    if (!rawTrees || typeof rawTrees !== "object" || Array.isArray(rawTrees)) {
      throw new Error("Could not locate TechTreeData.trees table");
    }

    const validTiers = new Set(["start", "small", "medium", "large"]);
    const validNodeTypes = new Set(Object.keys(NODE_TYPE_LABELS));
    const validCategories = new Set(Object.keys(CAT_LABELS));
    const imported = [];

    for (const [chassisId, rawTree] of Object.entries(rawTrees)) {
      if (!rawTree || typeof rawTree !== "object" || Array.isArray(rawTree)) continue;
      const rawNodes = toArray(rawTree.nodes);
      if (rawNodes.length === 0) continue;

      const nodes = [];
      const seenNodeIds = new Set();
      rawNodes.forEach(rn => {
        if (!rn || typeof rn !== "object") return;
        const id = String(rn.id || "").trim();
        if (!id || seenNodeIds.has(id)) return;
        seenNodeIds.add(id);

        const tier = validTiers.has(rn.tier) ? rn.tier : "small";
        let ring = 0;
        let angleDeg = 0;

        if (tier !== "start") {
          const hasRing = rn.ring !== undefined && rn.ring !== null && rn.ring !== "" && Number.isFinite(Number(rn.ring));
          const hasAngle = rn.angleDeg !== undefined && rn.angleDeg !== null && rn.angleDeg !== "" && Number.isFinite(Number(rn.angleDeg));
          if (hasRing && hasAngle) {
            ring = Math.max(1, Math.min(MAX_RINGS, Math.round(Number(rn.ring))));
            angleDeg = normDeg(Number(rn.angleDeg));
          } else if (Number.isFinite(Number(rn.x)) && Number.isFinite(Number(rn.y))) {
            const x = Number(rn.x);
            const y = Number(rn.y);
            ring = Math.max(1, Math.min(MAX_RINGS, Math.round(Math.hypot(x, y) / parsedRingStep)));
            angleDeg = normDeg(Math.round(((Math.atan2(y, x) * 180) / Math.PI) * 10) / 10);
          } else {
            ring = 1;
            angleDeg = 0;
          }
        }

        const normType = tier === "start" ? "upgrade" : normalizeNodeType(rn.nodeType, tier);
        const rawTargets = Array.isArray(rn.unlockTargets)
          ? rn.unlockTargets
          : (typeof rn.unlockTarget === "string" ? [rn.unlockTarget] : []);
        const unlockTargets = normType === "upgrade"
          ? []
          : rawTargets.map(t => String(t).trim()).filter(Boolean);
        nodes.push({
          id,
          name: String(rn.name || id),
          tier,
          ring,
          angleDeg,
          nodeType: normType,
          category: normType === "upgrade" || !validCategories.has(rn.category) ? "any" : rn.category,
          unlockScope: rn.unlockScope === "account" ? "account" : "chassis",
          cost: Math.max(0, Math.round(Number(rn.cost) || 0)),
          unlockTargets,
          designSpec: String(rn.designSpec || ""),
        });
      });

      if (nodes.length === 0) continue;

      let startNode = nodes.find(n => n.tier === "start");
      if (!startNode) {
        startNode = {
          id: "start_" + chassisId,
          name: String(rawTree.name || chassisId),
          tier: "start",
          ring: 0,
          angleDeg: 0,
          nodeType: "upgrade",
          category: "any",
          unlockScope: "chassis",
          cost: 0,
          designSpec: String(rawTree.description || ""),
        };
        nodes.unshift(startNode);
        seenNodeIds.add(startNode.id);
      }

      const edges = [];
      const edgeSeen = new Set();
      const addEdge = (fromId, toId) => {
        if (!fromId || !toId || fromId === toId) return;
        if (!seenNodeIds.has(fromId) || !seenNodeIds.has(toId)) return;
        const key = `${fromId}->${toId}`;
        if (edgeSeen.has(key)) return;
        edgeSeen.add(key);
        edges.push({ from: fromId, to: toId });
      };

      const rawEdges = toArray(rawTree.edges);
      if (rawEdges.length > 0) {
        rawEdges.forEach(e => {
          if (e && typeof e === "object") addEdge(String(e.from || "").trim(), String(e.to || "").trim());
        });
      } else {
        rawNodes.forEach(rn => {
          if (!rn || typeof rn !== "object") return;
          const toId = String(rn.id || "").trim();
          toArray(rn.prerequisites).forEach(pid => addEdge(String(pid || "").trim(), toId));
        });
      }

      const existingChassis = project.chassisList.find(c => c.id === chassisId);
      const code = String(rawTree.code || existingChassis?.code || chassisId.slice(0, 3).toUpperCase() + "-00");
      const name = String(rawTree.name || startNode.name || existingChassis?.name || chassisId);
      const color = String(rawTree.color || existingChassis?.color || "#45e6ff");
      const description = String(rawTree.description || startNode.designSpec || existingChassis?.description || "");

      imported.push({
        chassis: { id: chassisId, code, name, color, description },
        tree: { nodes, edges },
      });
    }

    if (imported.length === 0) {
      throw new Error("No valid chassis tech trees found in Lua file");
    }
    return imported;
  }

  function importTechTreeLua(luaText) {
    const imported = parseTechTreeLua(luaText);
    pushHistory();

    const importedIds = new Set();
    imported.forEach(({ chassis, tree }) => {
      importedIds.add(chassis.id);
      const existing = project.chassisList.find(c => c.id === chassis.id);
      if (existing) {
        existing.code = chassis.code;
        existing.name = chassis.name;
        existing.color = chassis.color;
        if (chassis.description) existing.description = chassis.description;
      } else {
        project.chassisList.push(chassis);
      }
      project.trees[chassis.id] = tree;
    });

    if (!importedIds.has(project.activeChassisId)) {
      project.activeChassisId = imported[0].chassis.id;
    }

    selectedNodeId = null;
    selectedEdgeIndex = null;
    connectFromId = null;
    if (mode === "sim") resetSim();
    saveProject();
    refreshAll();
    fitView();
    const names = imported.map(item => item.chassis.name).join(", ");
    showToast(`Lua 파일에서 ${imported.length}개 섀시(${names})를 불러왔습니다.`);
  }

  document.getElementById("btnImportLua").addEventListener("click", () => document.getElementById("fileImportLua").click());
  document.getElementById("fileImportLua").addEventListener("change", e => {
    const file = e.target.files[0];
    if (!file) return;
    const reader = new FileReader();
    reader.onload = () => {
      try {
        importTechTreeLua(reader.result);
      } catch (err) {
        showToast("올바른 tech_tree_data.lua 파일이 아닙니다.");
      }
    };
    reader.readAsText(file);
    e.target.value = "";
  });

  function downloadText(filename, text) {
    const blob = new Blob([text], { type: "text/plain;charset=utf-8" });
    const url = URL.createObjectURL(blob);
    const a = document.createElement("a");
    a.href = url;
    a.download = filename;
    document.body.appendChild(a);
    a.click();
    a.remove();
    URL.revokeObjectURL(url);
  }

  // Canvas Pointer Interactions
  canvas.addEventListener("contextmenu", e => e.preventDefault());

  canvas.addEventListener("mousedown", e => {
    const rect = canvas.getBoundingClientRect();
    const sx = e.clientX - rect.left;
    const sy = e.clientY - rect.top;
    const w = screenToWorld(sx, sy);
    mouseWorld = w;

    // Panning (middle/right click or Space+left)
    if (e.button === 1 || e.button === 2 || (e.button === 0 && spaceDown)) {
      isPanning = true;
      panStart = { x: sx, y: sy, cx: cam.x, cy: cam.y };
      canvas.style.cursor = "grabbing";
      return;
    }
    if (e.button !== 0) return;

    const hitNode = hitTestNode(w.x, w.y);

    if (mode === "sim") {
      if (hitNode) toggleSimNode(hitNode);
      return;
    }

    // Shift + Drag quick directed connect
    if (e.shiftKey && hitNode) {
      shiftConnectSource = hitNode.id;
      selectedNodeId = hitNode.id;
      selectedEdgeIndex = null;
      refreshInspector();
      draw();
      return;
    }

    // Connect tool
    if (activeTool === "connect") {
      if (hitNode) {
        if (!connectFromId) {
          connectFromId = hitNode.id;
          selectedNodeId = hitNode.id;
          refreshInspector();
          draw();
        } else {
          toggleDirectedEdge(connectFromId, hitNode.id);
          connectFromId = null;
        }
      } else {
        connectFromId = null;
        draw();
      }
      return;
    }

    // Placement tools (1/2/3)
    if (activeTool === "small" || activeTool === "medium" || activeTool === "large") {
      if (hitNode) {
        selectedNodeId = hitNode.id;
        selectedEdgeIndex = null;
        refreshInspector();
        draw();
        return;
      }
      const polar = worldToPolarSnap(w.x, w.y);
      addNodeAt(activeTool, polar.ring, polar.angleDeg);
      return;
    }

    // Select / drag mode
    if (hitNode) {
      selectedNodeId = hitNode.id;
      selectedEdgeIndex = null;
      if (hitNode.tier !== "start") {
        draggingNode = hitNode;
        dragMoved = false;
      }
      refreshInspector();
      draw();
      return;
    }

    const hitEdge = hitTestEdge(w.x, w.y);
    if (hitEdge !== null) {
      selectedEdgeIndex = hitEdge;
      selectedNodeId = null;
      refreshInspector();
      draw();
      return;
    }

    selectedNodeId = null;
    selectedEdgeIndex = null;
    refreshInspector();
    draw();
  });

  window.addEventListener("mousemove", e => {
    const rect = canvas.getBoundingClientRect();
    const sx = e.clientX - rect.left;
    const sy = e.clientY - rect.top;
    const w = screenToWorld(sx, sy);
    mouseWorld = w;

    const polar = worldToPolarSnap(w.x, w.y);
    document.getElementById("hudRing").textContent = "R" + polar.ring;
    document.getElementById("hudAngle").textContent = polar.angleDeg.toFixed(1) + "°";

    if (isPanning) {
      cam.x = panStart.cx - (sx - panStart.x) / cam.zoom;
      cam.y = panStart.cy - (sy - panStart.y) / cam.zoom;
      draw();
      return;
    }

    if (draggingNode) {
      if (!dragMoved) {
        pushHistory();
        dragMoved = true;
      }
      draggingNode.ring = polar.ring;
      draggingNode.angleDeg = polar.angleDeg;
      document.getElementById("inpRing").value = draggingNode.ring;
      document.getElementById("inpAngle").value = draggingNode.angleDeg;
      draw();
      return;
    }

    if (shiftConnectSource || connectFromId) {
      draw();
    }
  });

  window.addEventListener("mouseup", e => {
    if (isPanning) {
      isPanning = false;
      canvas.style.cursor = "default";
    }
    if (draggingNode) {
      draggingNode = null;
      if (dragMoved) saveProject();
    }
    if (shiftConnectSource) {
      const rect = canvas.getBoundingClientRect();
      const w = screenToWorld(e.clientX - rect.left, e.clientY - rect.top);
      const target = hitTestNode(w.x, w.y);
      if (target && target.id !== shiftConnectSource) {
        toggleDirectedEdge(shiftConnectSource, target.id);
      }
      shiftConnectSource = null;
      draw();
    }
  });

  canvas.addEventListener("dblclick", e => {
    if (mode !== "edit") return;
    const rect = canvas.getBoundingClientRect();
    const w = screenToWorld(e.clientX - rect.left, e.clientY - rect.top);
    if (hitTestNode(w.x, w.y)) return;
    const polar = worldToPolarSnap(w.x, w.y);
    const tier = (activeTool === "medium" || activeTool === "large") ? activeTool : "small";
    addNodeAt(tier, polar.ring, polar.angleDeg);
  });

  canvas.addEventListener("wheel", e => {
    e.preventDefault();
    if (e.deltaY === 0 || Math.abs(e.deltaX) > Math.abs(e.deltaY)) return;
    const rect = canvas.getBoundingClientRect();
    const sx = e.clientX - rect.left;
    const sy = e.clientY - rect.top;
    const before = screenToWorld(sx, sy);
    const factor = e.deltaY < 0 ? 1.12 : 1 / 1.12;
    cam.zoom = Math.max(0.25, Math.min(2.4, cam.zoom * factor));
    const after = screenToWorld(sx, sy);
    cam.x += before.x - after.x;
    cam.y += before.y - after.y;
    document.getElementById("hudZoom").textContent = Math.round(cam.zoom * 100) + "%";
    draw();
  }, { passive: false });

  // Keyboard shortcuts
  window.addEventListener("keydown", e => {
    const tag = (e.target.tagName || "").toLowerCase();
    const typing = tag === "input" || tag === "textarea" || tag === "select";

    if (e.code === "Space" && !typing) {
      spaceDown = true;
      canvas.style.cursor = "grab";
      e.preventDefault();
      return;
    }
    if (typing) return;

    if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === "z") {
      e.preventDefault();
      document.getElementById("btnUndo").click();
    } else if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === "y") {
      e.preventDefault();
      document.getElementById("btnRedo").click();
    } else if (e.key === "q" || e.key === "Q") {
      setTool("select");
    } else if (e.key === "e" || e.key === "E") {
      setTool("connect");
    } else if (e.key === "1") {
      setTool("small");
    } else if (e.key === "2") {
      setTool("medium");
    } else if (e.key === "3") {
      setTool("large");
    } else if (e.key === "r" || e.key === "R") {
      document.getElementById("btnToggleSpokes").click();
    } else if (e.key === "f" || e.key === "F") {
      fitView();
    } else if (e.key === "Delete" || e.key === "Backspace") {
      if (mode === "edit") deleteSelected();
    } else if (e.key === "Escape") {
      connectFromId = null;
      shiftConnectSource = null;
      draw();
    }
  });

  window.addEventListener("keyup", e => {
    if (e.code === "Space") {
      spaceDown = false;
      if (!isPanning) canvas.style.cursor = "default";
    }
  });

  window.addEventListener("resize", resizeCanvas);

  // Boot
  window.addEventListener("load", () => {
    document.documentElement.style.overscrollBehaviorX = "none";
    refreshAll();
    resizeCanvas();
    fitView();
  });
})();
