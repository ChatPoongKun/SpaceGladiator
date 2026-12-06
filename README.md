# Space Gladiator

LÖVE2D (`11.5`, Lua/LuaJIT) 기반의 관성 비행 아레나 슈터 & 하드포인트 슬롯 조립 게임입니다.

---

## 빠른 파일 찾기 (Agent Quick Lookup)

작업하려는 기능에 따라 아래 파일을 바로 열어 확인하세요.

| 작업 / 수정 대상 | 먼저 볼 파일 |
| --- | --- |
| 게임 루프, 화면 상태 머신(`title`/`armory`/`anomaly`/`warping`/`playing`/`pause`/`settings`/`stageClear`/`stageSummary`/`inventory`/`warpSelect`/`gameOver`/`results`/`replay`), 입력 라우팅, 테스트·보스 직행 CLI 진입점 | `main.lua` |
| LÖVE 창 크기·타이틀·VSync·MSAA·활성화 모듈 설정 | `conf.lua` |
| 플레이어 기체 관성 이동, 추진기 기반 회전·감속, 추력·중량 기반 속도/부스트, 실드 재생/아머/선체, 기체 렌더링 | `src/combat/ship.lua` |
| 플레이어 포탑 조준, LMB 주무기 / RMB 보조무기 분리 발사(확산탄·6발 일제 사격 미사일·1초 지속 추적 레이저) | `src/combat/turret.lua` |
| 적 기체 아키타입(`SPINNER` 포함), 어택 디렉터, 워프·경계 등장 텔레그래프, 조향 AI, 상호 충돌·파괴 | `src/combat/enemies.lua` |
| 적 투사체, 버스트 레이저, 탄막 패턴(`curtain`/`spiral`/`ring`), 그레이즈 연동 및 피격 이펙트 | `src/combat/enemy_fire.lua` |
| 보스 매니저 및 보스 3종(`Dreadnought`/`Ouroboros`/`Citadel`) 패턴·부위·HUD 상태 | `src/combat/bosses/init.lua` |
| 글래디에이터 점수(격파/미사일 회피/곡예 비행), 근접 회피 판정, 피버 모드, 팝업 | `src/combat/gladiator.lua` |
| 스테이지 6웨이브 진행, 조기 클리어, 3스테이지 보스전(`BOSS_INTERVAL = 3`), 보상 배율 관리 | `src/progression/stage.lua` |
| 스테이지 클리어 배너, 블래스트 셔터, 3개 워프 게이트 보상 선택, 하이퍼스페이스 워프 연출 | `src/progression/stage_transition.lua` |
| 섀시 기반 5종 하드포인트 슬롯 인벤토리 로직, 목업 리그 소켓, 중량 과적(200% 경고/300% 차단), 출격 검증, 로드아웃 저장(순수 Lua) | `src/progression/inventory.lua` |
| 기체 섀시 정의(5종 하드포인트 슬롯 수, 기본 스탯, 잠금 섀시) | `src/data/chassis_data.lua` |
| 5종 카테고리 모듈 목록·소켓 수·무기/방호/추진기(회전 속도 포함)/제너레이터 스탯·발사/피격 SFX 데이터 | `src/data/modules_data.lua` |
| 인런 모듈 소켓 튜닝용 목업 리그(Rig) 정의 | `src/data/rigs_data.lua` |
| PoE 스타일 뉴트럴 코어 영구 성장 테크트리 데이터 | `src/data/tech_tree_data.lua` |
| 4단계 등급(`NORMAL`/`UNCOMMON`/`RARE`/`LEGENDARY`) 정의 및 통합 색상 팔레트 | `src/data/rarity.lua` |
| 전투 원형 HUD(자원 링, 근접 페이드, 상태 표시) | `src/ui/hud.lua` |
| 보스 체력/트레일/인트로 배너 HUD | `src/ui/boss_hud.lua` |
| 상단 웨이브 모션 피버 게이지 | `src/ui/fever_bar.lua` |
| 워프 게이트 선택 텔레메트리 HUD | `src/ui/warp_hud.lua` |
| 듀얼 스파크 `WAVE #N` 배너 연출 | `src/ui/wave_banner.lua` |
| 리플레이 하단 진행 바 | `src/ui/replay_bar.lua` |
| UI 공용 테마 토큰, 이징, 그라데이션 메시 헬퍼 | `src/ui/theme.lua` |
| 타이틀 화면 전용 렌더러, 인트로·선택 보간·워프 전환 모션 | `src/ui/title_screen.lua` |
| 타이틀 화면 배경 실시간 AI 전투 데모(아머리 조립 기체 연동) | `src/ui/title_demo.lua` |
| 일시정지/설정/결과/스테이지 정산 메뉴 레이아웃 및 버튼 히트 테스트 | `src/ui/menu.lua` |
| AC6 스타일 틸트 Holo-Glass 아머리(UNIT/FRAME/INNER 조립 트리, 스펙 텔레메트리, 중량 과적 2단계 경고, 출격 검증) UI | `src/ui/armory_ui.lua` |
| 아머리 3D 원근 패널 투영, 가우시안 프로스티드 글래스 블러 셰이더, 테크니컬 그리드 배경 | `src/ui/armory_fx.lua` |
| 전투 중 읽기 전용 로드아웃 점검 및 목업 리그 소켓 테스트 오버레이(`Tab`/`I`) | `src/ui/inventory_ui.lua` |
| 인게임·리플레이 공용 전투 씬/배경/오버레이 렌더러 및 확장 레이어 레지스트리 | `src/visual/battle_scene.lua` |
| 레벨별 성운 셰이더 배경, 패럴랙스, 부스트/워프 줌·진동 | `src/visual/stage_background.lua` |
| 다층 패럴랙스 별빛 필드 및 워프 스타라이트 | `src/visual/starfield.lua` |
| 논리 아레나 크기(`1280×720`) 및 보스전 `+20%` 스케일(`BOSS_SCALE = 1.2`) 경계 브래킷 | `src/core/arena.lua` |
| 카메라 추적, 부스트 풀백 줌, 화면 흔들림 | `src/core/camera.lua` |
| 연속 원형 진입 충돌 및 축/선분 충돌 수학 | `src/core/collision.lua` |
| 방향 추진 WASD 비행 조작 입력 해석 | `src/core/controls.lua` |
| 가상 해상도(`1280×720`) 16:9 레터박스 뷰포트, 전체창/창/전체화면 모드 전환 및 설정 저장 | `src/core/display.lua` |
| 영어/한국어(EN/KO) 로컬라이징 및 언어 설정 저장 | `src/core/i18n.lua` |
| UI 폰트 전환(기본 `April16th-Promise` 포함 4종), 폴백 폰트 캐시, 설정 저장 | `src/core/fonts.lua` |
| `px`↔`km`/`km/s`, 회전 속도(`rad/s`·180° 선회 `ms`), 감속률(`%/s`·90% 감속 `ms`) 단위 변환·포맷 | `src/core/units.lua` |
| 효과음(SFX) 큐 정의, 보이스 풀, 무기별 피격음·레이저 지속음·선체 피격 순차 큐·리플레이 훅 | `src/audio/sfx.lua` |
| 레벨별 배경음악(BGM) 루프·전환 제어 | `src/audio/bgm.lua` |
| 확장 가능한 레이어 스냅샷 녹화, 하이라이트 구간 선정, 인게임 그래픽·SFX/BGM 연동 리플레이 재생 | `src/replay/replay.lua` |
| 리플레이 영상 렌더링, WAV 오디오 믹싱, FFmpeg MP4 내보내기 | `src/replay/replay_export.lua` |

---

## 디렉터리 구조

```text
Space Gladiator/
├── conf.lua                  # LÖVE 런타임 설정 (루트 필수)
├── main.lua                  # 게임 진입점 및 메인 오케스트레이터 (루트 필수)
├── README.md                 # 프로젝트 구조 및 파일 안내
├── AGENTS.md                 # 에이전트 작업 지침
├── credits.md                # 서드파티 오디오 라이선스 크레딧
├── Ideas/                    # 기획 메모 및 아이디어 문서
├── tools/
│   └── tech_tree_editor/     # PoE 스타일 뉴트럴 코어 테크트리 웹 기획 에디터
├── src/                      # 기능별 게임 소스 코드
│   ├── core/                 # 아레나, 카메라, 충돌 수학, 조작, 디스플레이, i18n, 폰트, 단위
│   ├── combat/               # 플레이어 기체, 포탑, 적 AI, 적 탄막, 보스(bosses/), 스코어/피버
│   ├── progression/          # 스테이지 진행, 셔터/워프 전환, 하드포인트 슬롯 인벤토리 로직
│   ├── data/                 # 섀시, 모듈, 목업 리그, 테크트리, 등급 정적 데이터 정의
│   ├── ui/                   # HUD, 보스/피버/워프/웨이브/리플레이 바, 아머리(UI/FX), 메뉴, 타이틀
│   ├── visual/               # 공용 전투 씬 렌더러, 레벨 배경 셰이더/패럴랙스, 별빛 필드
│   ├── audio/                # SFX 및 BGM 컨트롤러
│   └── replay/               # 하이라이트 리플레이 녹화/재생 및 FFmpeg 내보내기
├── assets/                   # 게임 리소스
│   ├── audio/                # SFX(.wav) 및 BGM/(.mp3)
│   ├── backgrounds/          # 타이틀 및 레벨 1~3 배경 이미지
│   ├── fonts/                # UI 폰트 (April16th-Promise.otf(기본), DriftMenu.ttf, PuzzleSansSuper.ttf, DOSSaemmul.ttf, OFL.txt)
│   └── items/                # 모듈(modules/) 및 칩(chips/) 아이콘 이미지
└── tests/                    # 테스트 스크립트 및 UI/기체 목업 (Git 무시)
```

---

## 모듈별 상세 인덱스

모든 모듈은 프로젝트 루트 기준 점 표기법(`require("src.<분류>.<파일명>")`)으로 로드합니다.

### `src/core/` — 엔진 기반, 수학 & 공통 유틸
| 파일 | Require 경로 | 역할 |
| --- | --- | --- |
| `src/core/arena.lua` | `src.core.arena` | 논리 전장 크기(`1280×720`) 고정, 보스전 `+20%` 스케일(`BOSS_SCALE = 1.2`) 및 경계 브래킷 렌더링 |
| `src/core/camera.lua` | `src.core.camera` | 기체 추적, 부스트 풀백 줌, 셰이크, 랩어라운드 오프셋 |
| `src/core/collision.lua` | `src.core.collision` | Swept circle entry 및 구간 교차 충돌 계산 |
| `src/core/controls.lua` | `src.core.controls` | 방향 추진 WASD 비행 조작 입력 해석 |
| `src/core/display.lua` | `src.core.display` | 16:9 레터박스 가상 뷰포트 변환, 전체창(기본)/창/전체화면 모드 및 설정 저장 |
| `src/core/i18n.lua` | `src.core.i18n` | 영어/한국어(EN/KO) 문자열 사전, 동적 번역 조회 및 `language_settings.txt` 저장 |
| `src/core/fonts.lua` | `src.core.fonts` | UI 폰트(`April16th-Promise` 기본, `Noto Sans`, `Puzzle Sans Super`, `DOS Saemmul`) 전환, 폴백 캐시, `font_settings.txt` 저장 |
| `src/core/units.lua` | `src.core.units` | `px`↔`km`/`km/s`, 회전 속도(`rad/s`·180° 선회 `ms`), 감속률(`%/s`·90% 감속 `ms`) 변환 및 포맷팅 |

### `src/combat/` — 전투, 보스 & 점수 시스템
| 파일 | Require 경로 | 역할 |
| --- | --- | --- |
| `src/combat/ship.lua` | `src.combat.ship` | 플레이어 물리(추력·중량 기반 속도/추력 가산 부스트/드리프트/추진기 기반 회전·감속), 실드 재생·아머·선체, 모듈 스탯 반영, 렌더링 |
| `src/combat/turret.lua` | `src.combat.turret` | 포탑 회전, LMB 주무기 / RMB 보조무기 분리 발사(확산탄·6발 각도 일제 사격 미사일·1초 지속 추적 레이저) |
| `src/combat/enemies.lua` | `src.combat.enemies` | 적 기체 정의(`SPINNER` 포함), 어택 디렉터, 워프·경계 등장 텔레그래프, 조향 AI, 질량·속도 상호 충돌 및 파괴 처리 |
| `src/combat/enemy_fire.lua` | `src.combat.enemy_fire` | 적 탄환/버스트 레이저/탄막 패턴(`curtain`/`spiral`/`ring`) 발사, 그레이즈 연동 및 충돌 업데이트 |
| `src/combat/gladiator.lua` | `src.combat.gladiator` | 격파·근접 회피·곡예 비행 점수 계산, 피버(오버드라이브) 게이지 및 시각 효과 |
| `src/combat/bosses/init.lua` | `src.combat.bosses` | 보스 레지스트리, ID/번호 해석, 보스 스폰·업데이트·HUD 상태 집계 및 충돌 처리 |
| `src/combat/bosses/dreadnought.lua` | `src.combat.bosses.dreadnought` | 보스 1 `Dreadnought` — 좌현 레일건·우현 박격포·상부 격납고 부위 파괴형 전함 |
| `src/combat/bosses/ouroboros.lua` | `src.combat.bosses.ouroboros` | 보스 2 `Ouroboros` — 다절 회전 뱀형 거대 보스 및 동력 노드 메커니즘 |
| `src/combat/bosses/citadel.lua` | `src.combat.bosses.citadel` | 보스 3 `Citadel` — 3섹터 회전 링 요새, 과부하 노드 및 레이저/탄막 패턴 |

### `src/progression/` — 스테이지 & 보상·빌드 로직
| 파일 | Require 경로 | 역할 |
| --- | --- | --- |
| `src/progression/stage.lua` | `src.progression.stage` | 스테이지 6웨이브 순차 진행, 잔여 적 가드, 조기 클리어, 3스테이지 보스전(`BOSS_INTERVAL = 3`) 및 보상 배율 관리 |
| `src/progression/stage_transition.lua` | `src.progression.stage_transition` | 클리어 배너, 블래스트 셔터 개폐, 경계 워프 게이트 3종, 하이퍼스페이스 워프 연출 |
| `src/progression/inventory.lua` | `src.progression.inventory` | 섀시 기반 5종 하드포인트 슬롯 장착/해제, 목업 리그 소켓, 중량 과적(200% 경고/300% 차단), 파생 스탯, 출격 검증 및 로드아웃 직렬화 순수 로직 |

### `src/data/` — 정적 아이템·성장 데이터
| 파일 | Require 경로 | 역할 |
| --- | --- | --- |
| `src/data/chassis_data.lua` | `src.data.chassis_data` | 기체 섀시(스트라이커 MK-I 및 잠금 섀시)의 기본 스탯과 5종 하드포인트 슬롯 수 정의 |
| `src/data/modules_data.lua` | `src.data.modules_data` | 주무기·보조무기·방호·추진기(회전 속도 `turnSpeed` 포함)·제너레이터 모듈의 소켓 수, 전투/성능 스탯, 태그, SFX·스타일, 등급, 아이콘 경로 |
| `src/data/rigs_data.lua` | `src.data.rigs_data` | 인런 모듈 소켓 튜닝용 목업 리그(Rig) 정의 |
| `src/data/tech_tree_data.lua` | `src.data.tech_tree_data` | `tools/tech_tree_editor`로 내보낸 PoE 스타일 뉴트럴 코어 영구 성장 테크트리 데이터 |
| `src/data/rarity.lua` | `src.data.rarity` | 4단계 등급(`NORMAL`/`UNCOMMON`/`RARE`/`LEGENDARY`) 정의 및 통합 색상 팔레트 |

### `src/ui/` — 인터페이스 & 오버레이
| 파일 | Require 경로 | 역할 |
| --- | --- | --- |
| `src/ui/hud.lua` | `src.ui.hud` | 하단 중앙 원형 네온 글래스 HUD 및 개체 근접 투명화(Proximity Fade) |
| `src/ui/boss_hud.lua` | `src.ui.boss_hud` | 상단 보스 체력 바, 지연 트레일 게이지, 인트로 및 근접 투명화 처리 |
| `src/ui/fever_bar.lua` | `src.ui.fever_bar` | 상단 중앙 웨이브 모션 피버 게이지 및 활성화/경고/쿨다운 상태 연출 |
| `src/ui/warp_hud.lua` | `src.ui.warp_hud` | 워프 게이트 선택 시 상단 텔레메트리 HUD |
| `src/ui/wave_banner.lua` | `src.ui.wave_banner` | 듀얼 스파크 추적 벡터 `WAVE #N` 배너 연출 |
| `src/ui/replay_bar.lua` | `src.ui.replay_bar` | 리플레이 화면 하단 웨이브 리본 진행 바 및 재생 위치 플레어 |
| `src/ui/theme.lua` | `src.ui.theme` | UI 공용 색상 토큰, 이징 함수 및 그라데이션/메뉴 라이트 메시 헬퍼 |
| `src/ui/title_screen.lua` | `src.ui.title_screen` | 타이틀 화면 전용 렌더러, 인트로·선택 보간·워프 전환 모션 |
| `src/ui/title_demo.lua` | `src.ui.title_demo` | 타이틀 화면 배경에서 아머리 조립 기체로 진행되는 실시간 AI 전투 데모 |
| `src/ui/menu.lua` | `src.ui.menu` | 공통 패널/버튼 메뉴(일시정지·설정·결과·스테이지 정산 등) 렌더러 및 마우스 히트 테스트 |
| `src/ui/armory_ui.lua` | `src.ui.armory_ui` | AC6 스타일 Holo-Glass 아머리(섀시 전환, UNIT/FRAME/INNER 슬롯 조립, 델타 스펙 텔레메트리, 중량 과적 경고(>200% 주황, >250%/차단 빨강), 출격 검증) UI |
| `src/ui/armory_fx.lua` | `src.ui.armory_fx` | 아머리 3D 원근 패널 투영, 가우시안 프로스티드 글래스 블러 셰이더, 테크니컬 그리드 배경 효과 |
| `src/ui/inventory_ui.lua` | `src.ui.inventory_ui` | 전투 중 읽기 전용 로드아웃 점검 및 목업 리그 소켓 장착/해제 오버레이(`Tab`/`I`) |

### `src/visual/` — 배경 & 공간 연출
| 파일 | Require 경로 | 역할 |
| --- | --- | --- |
| `src/visual/battle_scene.lua` | `src.visual.battle_scene` | 인게임·리플레이 공용 전투 씬/배경/오버레이 렌더러 및 확장 레이어 레지스트리 |
| `src/visual/stage_background.lua` | `src.visual.stage_background` | 레벨 1~3 배경 이미지 + 성운 모션 셰이더, 속도 기반 패럴랙스, 워프 줌/흔들림 |
| `src/visual/starfield.lua` | `src.visual.starfield` | 다층 별빛 패럴랙스 및 부스트/워프 시 별빛 스트리밍 연출 |

### `src/audio/` — 사운드
| 파일 | Require 경로 | 역할 |
| --- | --- | --- |
| `src/audio/sfx.lua` | `src.audio.sfx` | `assets/audio/*.wav` 기반 효과음 큐, 폴리포니 풀, 무기별 피격음, 레이저 지속음 페이드아웃, 선체 피격 순차 큐, 리플레이 훅 |
| `src/audio/bgm.lua` | `src.audio.bgm` | `assets/audio/BGM/` 레벨별 BGM 연속 재생 및 일시정지/전환 제어 |

### `src/replay/` — 하이라이트 리플레이
| 파일 | Require 경로 | 역할 |
| --- | --- | --- |
| `src/replay/replay.lua` | `src.replay.replay` | 확장 가능한 레이어 스냅샷 기록, 하이라이트 구간 추출, 인게임 그래픽·SFX/BGM 연동 재생 |
| `src/replay/replay_export.lua` | `src.replay.replay_export` | `BattleScene` 기반 오프라인 프레임 렌더링, `Sfx`/`Bgm` 기반 WAV 믹싱, FFmpeg MP4 내보내기 |

---

## 실행 및 테스트

### 게임 실행
```powershell
& "C:\Program Files\LOVE\love.exe" .
```

특정 보스전으로 바로 시작하려면 `--boss=<id>` 플래그를 전달합니다(`dreadnought`, `ouroboros`, `citadel` 또는 `1`~`3`).
```powershell
& "C:\Program Files\LOVE\love.exe" . --boss=dreadnought
```

### 테스트 실행 (CLI 플래그)
`main.lua`의 `love.load(args)`에서 아래 테스트 플래그를 지원합니다. 변경된 모듈과 직접 관련된 테스트만 선택해 실행하세요.

```powershell
& "C:\Program Files\LOVE\lovec.exe" . --test-inventory   # 하드포인트 슬롯 인벤토리·모듈·목업 리그·기체/포탑 연동
& "C:\Program Files\LOVE\lovec.exe" . --test-flow        # 메뉴·BGM·스테이지·워프 흐름 통합
& "C:\Program Files\LOVE\lovec.exe" . --test-bosses      # 보스 3종 메커니즘·+20% 보스 아레나·HUD·리플레이
& "C:\Program Files\LOVE\lovec.exe" . --test-waves       # 6웨이브 진행·조기 클리어·WAVE #N 배너 연출
& "C:\Program Files\LOVE\lovec.exe" . --test-replay      # 리플레이 하이라이트·레이어 스냅샷·인게임 렌더링·WAV 믹싱
```

---

## 코드 배치 규칙

1. `main.lua`와 `conf.lua`는 LÖVE2D 요구사항에 따라 **프로젝트 루트**에 유지합니다.
2. 신규 게임 스크립트는 역할에 맞는 `src/<분류>/` 폴더에 추가하고 `require("src.<분류>.<모듈>")` 형식으로 참조합니다.
3. 테스트 스크립트 및 목업/임시 파일은 `tests/` 폴더 안에 생성합니다(`AGENTS.md` 참조).
