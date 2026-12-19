# Space Gladiator

LÖVE2D (`11.5`, Lua/LuaJIT) 기반의 관성 비행 아레나 슈터 & 하드포인트 슬롯 조립 게임입니다.

---

## Unity 6 마이그레이션 (`feat/unity-migration`)

`unity/` 하위 폴더에 **Unity `6000.7.1f1` (Universal 2D / URP `17.7.0`)** 프로젝트가 구성되어 있습니다. Windows 파일시스템에서 기존 `assets/`와 `Assets/` 충돌을 피하고 LÖVE2D 레퍼런스 빌드(`love .` / `lovec . --test-*`)를 병행 실행하기 위해 `unity/` 서브폴더를 사용합니다.

- **Unity Hub 등록**: **Projects → Add → Add project from disk** → `unity/` 폴더 선택
- **아키텍처 (Phase 0)**: `unity/Assets/_Project/` 아래 8개 `.asmdef` 계층(`SG.Core`, `SG.Data`, `SG.Sim`, `SG.Replay`는 Pure C# `noEngineReferences: true`; `SG.Presentation`, `SG.App`, `SG.Editor`, `SG.Tests.EditMode`) 및 `unity/Assets/Resources/Data/` JSON SSOT 구성
- **코어 시뮬레이션 & 프로토타입 씬 (Phase 1)**: `unity/Assets/_Project/Scenes/ArenaPrototype.unity` — 60Hz 고정 틱(`SimulationWorld`), 토로이달 4채널 관성 비행·부스트/페이즈시프트/오버드라이브·연속 충돌·3중 방호·`spread turret` 발사 및 디버그 렌더러 (`WASD` 이동, `Space` 부스트, `LMB`/`RMB` 조준 사격·보조무기, `1`–`6` 무장 프리셋 전환, `F1` 웨이브 소환, `F2`–`F4` 보스 3종 직통 테스트, `F5` 다음 스테이지, `T` 피격 테스트, `B` 보스 스케일 `1.2x` 전환, `R` 리셋)
- **인벤토리 · 스탯 파이프라인 · 전체 무기 기믹 · 드론/디코이 (Phase 2)**:
  - `LoadoutInventory`, `ModuleEffectsPipeline`, `StatCalculator`: 하드포인트 슬롯 장착, 리그 소켓(태그/스탯/조건부 버프 `Flywheel`·`PhaseAmp`·`LowBatteryPower`), 중량 과부하(200%~300% smoothstep 패널티 및 >300% 출격 차단), 무기 DPS 계산, `hardpoints_v1` 직렬화/역직렬화
  - `TurretState`, `ProjectilePool`, `CompanionSystem`, `ITargetQuery`: 1/60s 서브스텝 분할 다중 무기 발사(`Beam`, `Plasma` 채널링, `Charge` 레일건/무한 관통, 곡률/직선 로켓, 탄약 스톡파일, 지뢰 체인 폭발, 연쇄 번개, 스태시스 감속장, 스핀업, 키네틱 방벽, 자동 사출 어설트/디펜스 드론 및 홀로그램 디코이)
- **적 AI · 탄막 · 보스 3종 · 웨이브/워프 · 글래디에이터 피버 (Phase 3)**:
  - `EnemySystem`, `EnemyFireSystem`: 4종 적(`WEDGE`, `EQUILATERAL`, `OBTUSE`, `SPINNER`) AI 및 Attack Director 동시 공격 제한, 18웨이브 설계도·처치 트리거 증원, 탄막 풀/요격/그레이즈/무해 소멸, `ITargetQuery` 통합
  - `BossSystem`, `BossDreadnought`, `BossOuroboros`, `BossCitadel`: 부위별 콜라이더·실드/과부하·페이즈 2 전환(`1.2x` 아레나 확장), 스파이날 빔·차원 포탈·모드 전환 구현
  - `StageManager`, `StageTransitionState`, `GladiatorScoreSystem`: `3×3×6` 스테이지 진행, 셔터/경계 워프 게이트/보상, 근접 회피·피버 `2x` 점수 및 스테이지 정산 (`EditMode` 테스트 28/28 통과)
- **프로시저럴 메시 배처 · URP 2D 셰이더 · 전투 피드백 · 오디오 (Phase 4)**:
  - `SG_VectorUnlit`, `SG_StageBackground`, `SG_ShieldArcCloud`, `SG_FrostedGlass`: URP 2D 커스텀 HLSL 셰이더 4종 및 `Resources/{Audio,Backgrounds,Items,Fonts}` 에셋 임포트
  - `ProceduralMeshCache`, `DynamicGeometryBatcher`, `StarfieldBackgroundRenderer`, `BattleSceneRenderer`: 이어클리핑 섀시/적/보스 3종 메시, Alpha+Additive 동적 배칭, 3레이어 시차 성운 배경, 토로이달 랩어라운드·셔터·워프 연출
  - `CombatFeedbackController`, `AudioSettingsState`, `ProceduralSfxLibrary`, `ProceduralBgmPlayer`, `AudioEventRouter`: 선체 히트스톱(`0.085s`), 카메라 셰이크, 저실드/저아머 경고, 32종 SFX 큐 및 PCM 폴백 합성 (`EditMode` 테스트 34/34 통과)
- **테크 트리 · 세이브/로드 · 타이틀 AI 데모 · uGUI · 메인 씬 (Phase 5)**:
  - `TechTreeService`, `SaveProfileService`, `TitleDemoAI`, `LoadoutComparisonService`: 뉴트럴 테크트리 해금/선행(`AND`/`OR`)/환불·초기화·2홉 BFS 전장의 안개·`StatCalculator` 스탯 합산, 원자적 JSON 세이브(`schemaVersion=1` 및 손상 복구), 타이틀 AI 자율 비행 데모, 무기고 스탯 델타 비교
  - `GameStateMachine`, `SpaceGladiatorApp`, 프로시저럴 `UnityEngine.UI` 뷰 5종(`CombatHudView`, `TitleMenuView`, `ArmoryAndInventoryView`, `TechTreeView`, `SettingsView`): 타이틀→무기고→테크트리→전투→일시정지→게임오버 전체 게임 루프 통합
  - `MainSceneSetup`, `SpaceGladiatorToolsWindow`: `unity/Assets/_Project/Scenes/MainGame.unity` 생성 및 Build Scene 0 등록 (`EditMode` 테스트 39/39 통과)
- **30Hz 리플레이 · 하이라이트 추출 · 보간 재생 · 익스포터 (Phase 6)**:
  - `ReplayModels`, `ReplayRecorder`, `SnapshotInterpolator`: `SG.Replay` (Pure C#) 30Hz 스냅샷 캡처, 흥분도 기반 하이라이트 피크 구간 자동 추출, 토로이달 경계 랩어라운드 최단 거리·각도 보간(`IRenderStateProvider` 구현) 및 동기화 SFX 큐 재생
  - `ReplayBarView`, `ReplayExporter`: 타임라인 스크러버·배속(`0.25x`~`2x`)·피크 점프 UI 및 오프스크린 `RenderTexture` PNG 시퀀스/선택적 `ffmpeg` MP4 내보내기 지원 (`EditMode` 전체 스위트 41/41 통과)
- **패리티 재구축 M1 — 렌더링 기반 · 셰이더 · i18n · Visual QA (완료 M1~M5)**:
  - `SG_VectorUI`, `SG_GaussianBlur`, `SG_RadialGlow` 셰이더 추가 및 전체 커스텀 셰이더 `LightMode=Universal2D`·`_SG_SimTime`·UI Stencil 지원
  - `VectorCanvasGraphic`(1280×720 가상 좌표 벡터 UI 배처), `ThemeTokens`, `ViewportLetterboxController` / `DisplaySettingsState`, `LocalizationService`(`i18n.json` KO/EN + 4종 폰트 스위처)
  - `SG_FrostedGlassBackdropFeature`(URP 17 Render Graph `320×180` 2-패스 가우시안 블러 → `_SG_FrostedBgTex`) 및 `VisualQaCapture` 1280×720 자동 PNG 캡처 (`EditMode` 45/45 통과)
- **패리티 재구축 M2 — 풀 스테이지/리그 루프 & 보스·0.5x 슬로우모 리플레이 코어**:
  - `LoadoutComparisonService.CompareRigCandidate`, `SimulationWorld.PauseAtStageSummaryOnClear` / `ConfirmStageSummaryToWarp` / `TrySocketRigInRun` / `TryUnsocketRigInRun`, `GameStateMachine`(`StageSummary`, `InRunInventory`): 스테이지 정산·런 중 리그(칩) 장착 및 스탯 비교 루프 구현
  - `ReplayRecorder` / `SnapshotInterpolator` / `ReplayBossProxy`: 보스 3종·빔·포탈·무기 VFX·사망 버스트·점수 팝업 전체 스냅샷 및 분석형 하이라이트(`SelectHighlightWindow` 6.0s) · 닫힌형 `0.5x` 램프-홀드-램프 슬로우모 시간 매핑(`MapPlaybackTime` / `MapSourceTime`) 및 피치 보정 (`EditMode` 49/49 통과)
- **패리티 재구축 M3 — 다층 벡터 전투 그래픽 · 원형 콕핏 HUD · Fever/Wave/Warp/Boss HUD**:
  - `DynamicGeometryBatcher` / `ProceduralMeshCache` / `BattleSceneRenderer` / `StarfieldBackgroundRenderer`: 영구 자식 `MeshRenderer` 3계층(`SG_BgQuad`, `SG_BatchAlpha`, `SG_BatchAdditive`) + 전 셰이더 `Zero One` 알파 보존 블렌드 및 sRGB 심우주 명암 보정으로 플레이어·적 4종·보스 3종·포탄/빔/오라 다층 아웃라인·글로우 렌더링 구축
  - `CombatHudView` (`VectorCanvasGraphic` Alpha+Additive + `SG_ShieldArcCloud`): 화면 하단 `R=86` 근접 페이드 원형 콕핏 HUD(동심원 실드/아머/선체 분할 아크, 좌·우 외곽 무기 게이지, 25단 속도 눈금, `24×3` 캐패시터 도트 매트릭스), 상단 옵티컬 `FeverBar`·웨이브 배너·역사다리꼴 워프 HUD·보스 부위 칩 HUD·현지화 모달(일시정지/스테이지 정산/게임오버) 구현 (`EditMode` 49/49 및 M3 Visual QA PNG 검증 통과)
- **패리티 재구축 M4 — 3D 퍼스펙티브 프로스티드 글래스 AC6 무기고 · 궤도 테크트리 · 인런 칩 소켓 · 타이틀 · 설정 · 옵티컬 리플레이**:
  - `PerspectiveUICamera`(URP Overlay, FOV `35°`) + `PerspectiveCanvas` + `SG_FrostedGlass` 블러 글래스 백드롭 구성
  - `TitleMenuView`(중앙 쉬머 로고, 좌측 45° 베벨 빙하 유리 메뉴 플레이트, 패럴랙스), `ArmoryAndInventoryView`(AC6 3단 `±7°` 3D 틸트 무기고·`UNIT`/`FRAME`/`INNER` 트리·PNG 아이콘·중앙 갠트리·`SHIP SPEC` 델타), `TechTreeView`(3D 틸트 극좌표 궤도 그래프·2홉 안개·`1.0s` 홀드 해금/해제), `InRunInventoryView`(`Tab`/`I` 인런 칩 소켓 오버레이 & `CompareRigCandidate`), `SettingsView`(오디오·KO/EN·폰트·디스플레이·초기화 확인), `ReplayBarView`(옵티컬 사인파 스크러버·하이라이트 마커·`0.5x` 슬로우모) 구현
- **패리티 재구축 M5 — Visual QA 최종 잠금 & KO/EN 전 화면 검증**:
  - `VisualQaCapture` 1280×720 자동 PNG 캡처(`Title`, `Combat`, `Boss`, `Armory`, `TechTree`, `Replay 0.5x` 및 KO/EN) 전수 시각 검수 완료 및 전체 `EditMode` 테스트 스위트 55/55 통과 (`failed="0" skipped="0"`)
- **패리티 재구축 M6 — 실제 LÖVE2D `1280×720` 스크린샷 1:1 대조 재구축 & 파티클/블룸 업그레이드**:
  - `tests/capture_love_refs/`(Git 무시)로 원본 `main.lua`의 실제 `1280×720` 스크린샷 8장을 캡처해 전 화면을 나란히 대조 재구축: `TitleMenuView`(2단 `SPACE`/`GLADIATOR` 윙·호라이즌 빔·7정점 베벨 `LAUNCH` 플레이트), `LoveHullGeometry`/`BattleSceneRenderer`(`SERAPH`, `SPEAR`/`BOLTTHROWER`/`RAZOR SPECTRE`, 15플레이트 `Aurelia Dreadnought`), `CombatHudView`(물결형 `FeverBar`, `BossHud` 우측 상태 필·4개 부위 칩, 콕핏 수치 레이아웃), `ArmoryAndInventoryView`(18행 4섹션 `SHIP SPEC`·비교 델타·컬러 태그 필), `TechTreeView`(퍼스펙티브 그리드·다각형 엠블럼·`1.0s` 외곽 홀드 차지·`NODE SPEC`), `InRunInventoryView`(3열 `RIG BAY`·`전체`/`호환` 즉시 필터), `SettingsView`(글레이셔 다크 프로스티드 글래스), 미니멀 옵티컬 `ReplayBarView`
  - `SG_ParticleGlow` + `CombatParticleSystem`(2048 Zero-GC 풀링 파티클), URP 선택적 HDR `Bloom`(`MainGameBloomProfile.asset`), `VectorCanvasGraphic`(`VirtualSizeOverride` · 4링 가우시안 할로/플레어/웨이브), Linear ColorSpace(`m_ActiveColorSpace: 1`) sRGB→Linear 정점 컬러 디코딩(`SG_VectorUnlit` · `SG_ParticleGlow`) 및 오라 painter's order 분리 적용 (`EditMode` 전체 스위트 58/58 통과, `failed="0" skipped="0"`)
- **패리티 재구축 M7 — LÖVE2D 코드 레벨 게임플레이·AI·무기·UI 상호작용 정밀 패리티 수정**:
  - **투사체·무기·컴패니언·리그 (`P1`)**: 플레이어 투사체/곡률 로켓/유도 미사일/지뢰의 토로이달 `Wrap` 및 고스트 렌더링 제거, `dt == 0` 체인 지뢰 즉시 폭발, 테슬라 연쇄 번개 3회 점프(`TryFindNearestTargetExcluding`), 레이저 이미터 `null` 사거리 뷰포트 클리핑, `rig_phase_leap`/`rig_regen_brake` 이중 합산 수정, 부스트 플레임 타깃별 타이머, 디코이 장착 주무장(`0.5x`) 사격 및 `±18°` 사격각, 무기/배리어/스테이시스/드론/디코이 렌더링 패리티 보강
  - **적 AI·웨이브·보스·키네틱 방벽 (`P2`)**: 뉴턴 추진 기반 적 비행/감속·`WEDGE` 편대 조율 및 단독 돌진/선회, `EQUILATERAL` 코너 탈출/반동 제한, `OBTUSE`/`SPINNER` 버스트 조기 종료, 스테이지 1 전체 17개 웨이브 및 스테이지 2+ 템플릿 4종 복원, 외곽 `+18px` 키네틱 방벽 전방 호 요격, 우로보로스 14세그먼트/`52px` 간격/광역 단일 피격 수정, 드레드노트 파괴 파츠 스파크, 시타델 콜라이더 갱신
  - **코어 루프·피드백·카메라 (`P3`)**: 다중 틱 이벤트 보존(`clearEvents: false`), 전투 중 `ScoreMultiplier == 1.0` 유지, 스테이지별 명중률 정산·각성 트리거 큐, 보스 전용 아레나 확장, 엔트리 워프(`GameScreenState.Warping`) 및 96개 워프 스트릭, 저체력 경고 히스테리시스(`shield == 0` 발동 / `>= 10%` 해제), 결정론적 멀티 주파수 셰이크, 지수 줌 이징
  - **UI 상호작용 & 테크트리 (`P4`)**: 테크트리 `upgrade` 노드 전용 보너스 제한 및 드래그 팬/휠 줌/섀시 화살표 전환, `ArmoryAndInventoryView`(`BeginSession`, 유효성 검증 이탈 모달, `RectMask2D` 스크롤, 호버 실시간 비교·우클릭 해제, 동적 `StatTags` 필), `InRunInventoryView`(스크롤, 비호환 리그 딤 처리, 호버 비교), `TitleMenuView`/`SettingsView`/`CombatHudView`/`ReplayBarView` 키보드·마우스 상호작용 및 생성자 초기 동기화 보완
  - **회귀 테스트 (`P5`)**: `M7CodeParityAuditTests` 9개 추가 및 `Phase4PresentationAndAudioTests` 저체력 히스테리시스 기대값 LÖVE2D 동기화 (`EditMode` 전체 스위트 67/67 통과, `failed="0" skipped="0"`) + Visual QA 재캡처 확인
- **패리티 재구축 M8 — LÖVE2D 전수 시각·글로우·HUD·오목 3D 아머리·스탯 패리티 재구현 (Stages 1~5 완료)**:
  - **Stage 1 (`0a84aeb`)**: URP Global Bloom 서브에셋 직렬화 복구, `SG_VectorUnlit` HDR `_HdrScale`, 3계층 배칭(`AdditiveBehind` → `Alpha` → `Additive`), 4× MSAA, 6링 가우시안 할로/그라데이션, 배경 알파(`0.40`/`0.50`)·레터박스 클리어 카메라, `UnitsFormatter`, `ComputedBuild.Thrust`, `April16th-Promise` / `DriftMenu.ttf` 폰트 분리
  - **Stage 2 (`ea89b83`)**: 일반 스테이지 전장 테두리 완전 제거(보스 `1.2x` 전용), 후면 컨투어 블룸 기체/6스톱 내측 페더 실드/에임 라인/무기 9종/적 4종(`SPINNER` 신설)/보스 3종(드레드노트·우로보로스·시타델) 고도화
  - **Stage 3 (`9516b40`)**: 워프 스트릭 잔류 수정·2패스 3색 스트릭·수평 블래스트 셔터·피버 월드 VFX·스무스 `LowArmorAura`·히트스톱 동결 선체 플래시·`VisualQaCapture` 단일 패스 `PerspectiveUICamera` 합성 수정
  - **Stage 4 (`15a3a4a`)**: `SG_HullSteel` 다이아몬드 플레이트 & 곡면 `SG_ShieldArcCloud` 아크 메시, `VectorGlyphs` 중공 `WAVE #N`, 240° 바이탈 아크·24×3 캐패시터·`1/10 km/s` 분리 속도계·하→상 전격 무기 게이지·6종 근접 페이드·스프링 `FeverBar`·`BossHud` 경고 배너·9레이어 워프 바이저·플로팅 팝업·둥근 모달, `DriftMenu.ttf` 글리프 트래킹 타이틀, 미니멀 `ReplayBarView`
  - **Stage 5 (`f36b532`)**: `PerspectiveUICamera` FOV `39.6°` 및 오목(Concave) 3D 윙(`-22.92°` / `+22.92°`)·기울어진 `ARMORY`/`저장 후 나가기`/박스형 키캡 조작설명·좌측 2단 분리(`444+6+118`/`336+6+226`)·`-14°` 그리드·`SHIP SPEC` 18행 전수 교정(`Thrust=80`, 순공급 `+34.0 GJ/s`, 합산 연사율, `UsableMaxBattery`, `MaxSingleActionBatteryCost`, `(698ms)`/`(768ms)`, 삼각형/색상 분리, `TAB` 18↔9 토글), 테크트리 오목 프레임·`28.65°/4.01°` 보드·7링 아스트롤라베·2패스 홀드 링, 인런 인벤토리 좌측 2단 분리·`LMB`/`RMB` 배지·소켓 다이아 버튼·호환 우선 정렬 (`EditMode` 67/67 통과 및 8종 Visual QA 스크린샷 대조 검증 완료)
- **Lua → JSON 데이터 추출**: LÖVE2D 소스(`src/data/*`, `i18n.lua`, `enemies.lua`)를 Unity `+Y Up / CCW` 좌표계 JSON으로 내보내기
  ```powershell
  & "C:\Program Files\LOVE\lovec.exe" tools/export_unity_data
  ```
- **공식 Unity CLI (`unity`) + `com.unity.pipeline`**: 에디터를 연 상태에서 라이브 씬/오브젝트 제어, 리컴파일, 테스트, PlayMode 내 `script eval` 및 메서드 리로드를 수행합니다.
  ```powershell
  unity status --project-path ".\unity"
  unity command script recompile --project-path ".\unity"
  unity command test run --mode editor --project-path ".\unity"
  ```

---

## 실행 및 테스트 (LÖVE2D 레퍼런스)

```powershell
& "C:\Program Files\LOVE\love.exe" .                    # 게임 실행
& "C:\Program Files\LOVE\love.exe" . --boss=dreadnought # 보스 직행 (dreadnought / ouroboros / citadel 또는 1~3)
```

테스트는 `main.lua` CLI 플래그로 실행하며, 변경된 모듈과 직접 관련된 항목만 선택해 실행합니다.

```powershell
& "C:\Program Files\LOVE\lovec.exe" . --test-inventory   # 하드포인트 인벤토리·모듈·리그·기체/포탑 연동
& "C:\Program Files\LOVE\lovec.exe" . --test-modules     # 신규 모듈 및 범용 모듈·리그 효과 파이프라인
& "C:\Program Files\LOVE\lovec.exe" . --test-flow        # 메뉴·BGM·스테이지·워프 흐름 통합
& "C:\Program Files\LOVE\lovec.exe" . --test-bosses      # 보스 3종 메커니즘·보스 아레나·HUD·리플레이
& "C:\Program Files\LOVE\lovec.exe" . --test-waves       # 웨이브 진행·조기 클리어·웨이브 배너 연출
& "C:\Program Files\LOVE\lovec.exe" . --test-replay      # 리플레이 하이라이트·스냅샷·렌더링·WAV 믹싱
& "C:\Program Files\LOVE\lovec.exe" . --test-hud-weapons # HUD 외곽 무기 쿨다운·충전 게이지
```

---

## 디렉터리 구조

```text
Space Gladiator/
├── conf.lua                  # LÖVE 런타임 설정 (루트 필수)
├── main.lua                  # 게임 진입점 및 메인 루프 (루트 필수)
├── README.md                 # 프로젝트 구조 및 실행 안내
├── AGENTS.md                 # 에이전트 작업 지침
├── credits.md                # 서드파티 오디오 라이선스 크레딧
├── Ideas/                    # 기획 메모 및 아이디어 문서
├── tools/tech_tree_editor/   # 뉴트럴 코어 테크트리 웹 기획 에디터
├── src/                      # 게임 소스 코드 (core, combat, progression, data, ui, visual, audio, replay)
├── assets/                   # 리소스 (audio, backgrounds, fonts, items)
└── tests/                    # 테스트 스크립트 및 목업 (Git 무시)
```

---

## 모듈 인덱스

모든 `src/` 모듈은 `require("src.<분류>.<파일명>")` 형식으로 로드합니다(예외: `src/combat/bosses/init.lua` → `src.combat.bosses`).

| 분류 | 파일 | 역할 |
| --- | --- | --- |
| 루트 | `main.lua` | 게임 루프, 화면 상태 머신, 입력 라우팅, CLI 테스트·보스 진입점 |
| 루트 | `conf.lua` | LÖVE 창 크기·타이틀·VSync·MSAA·활성화 모듈 설정 |
| `src/core/` | `arena.lua` | 논리 전장 크기(`1280×720`), 보스전 스케일(`1.2`), 경계 브래킷 |
| `src/core/` | `camera.lua` | 기체 추적, 부스트 풀백 줌, 셰이크, 랩어라운드 오프셋 |
| `src/core/` | `collision.lua` | 연속 원형 진입 및 축·선분 충돌 계산 |
| `src/core/` | `controls.lua` | 방향 추진 WASD 비행 조작 입력 해석 |
| `src/core/` | `display.lua` | 16:9 레터박스 가상 뷰포트, 화면 모드 전환 및 설정 저장 |
| `src/core/` | `i18n.lua` | 영어/한국어(EN/KO) 로컬라이징 및 언어 설정 저장 |
| `src/core/` | `fonts.lua` | UI 폰트 전환, 폴백 캐시 및 폰트 설정 저장 |
| `src/core/` | `units.lua` | 거리·속도·선회·감속·에너지(`GJ`/`GJ/s`) 단위 변환 및 포맷팅 |
| `src/core/` | `math_util.lua` | `clamp`, `lerp`, `hypot`, 최단 각도 차, 랩어라운드 좌표 차 공통 수학 유틸 |
| `src/core/` | `deps.lua` | 분할 서브모듈(`deps`/`ctx`) 필수 의존성 로드 시점 검증 헬퍼 |
| `src/combat/` | `ship.lua` | 플레이어 관성 물리·부스트·회전·감속, 방호(실드/아머/선체) 및 모듈 효과 적용 |
| `src/combat/` | `ship_render.lua` | 섀시 절차적 메시·실루엣 글로우·배리어/실드 그라데이션·부스트 화염·파괴 렌더링 |
| `src/combat/` | `ship_replay.lua` | 플레이어 기체 상태 리플레이 스냅샷 캡처 및 보간 프록시 |
| `src/combat/` | `turret.lua` | 포탑 조준, LMB 주무기 / RMB 보조무기 발사 및 무기 기믹·투사체 시뮬레이션 |
| `src/combat/` | `turret_render.lua` | 포탑 마운트, 조준선, 투사체·빔·폭발·체인아크·슬로우 필드 렌더러 |
| `src/combat/` | `turret_replay.lua` | 포탑·투사체·빔·파티클 리플레이 스냅샷 캡처 및 보간 프록시 |
| `src/combat/` | `companions.lua` | 자율 공격 드론 및 홀로그램 디코이 소환체 AI·전투·렌더링 |
| `src/combat/` | `enemies.lua` | 적 아키타입, 어택 디렉터, 등장 텔레그래프, 조향 AI, 플레이어 충돌·파괴 |
| `src/combat/` | `enemies_render.lua` | 적 기체·스피어·레이저 텔레그래프·파괴 이펙트 절차적 메시 렌더링 |
| `src/combat/` | `enemies_replay.lua` | 적 기체·텔레그래프·사망 파티클 리플레이 스냅샷 캡처 및 보간 프록시 |
| `src/combat/` | `enemy_fire.lua` | 적 투사체·레이저·탄막 패턴, 그레이즈 연동, 탄환 HP 및 요격 처리 |
| `src/combat/` | `gladiator.lua` | 격파·회피·곡예 점수 계산, 피버 모드 게이지 및 팝업 |
| `src/combat/` | `feedback.lua` | 피격 셰이크·히트스톱·선체 플래시·저실드/저아머 경고 오라 피드백 제어 |
| `src/combat/` | `bosses/init.lua` | 보스 레지스트리, 스폰·업데이트·HUD 상태 집계 및 충돌 처리 |
| `src/combat/` | `bosses/dreadnought.lua` | 보스 1 `Dreadnought` (다중 부위 파괴형 전함 패턴) |
| `src/combat/` | `bosses/ouroboros.lua` | 보스 2 `Ouroboros` (다절 회전 뱀형 거대 보스 및 동력 노드) |
| `src/combat/` | `bosses/citadel.lua` | 보스 3 `Citadel` (3섹터 회전 링 요새 및 과부하 노드) |
| `src/progression/` | `stage.lua` | 6웨이브/3스테이지(레벨당 18웨이브) 진행, 시간차·트리거 증원, 3스테이지 6웨이브 보스전 및 보상 배율 관리 |
| `src/progression/` | `stage_transition.lua` | 클리어 배너, 블래스트 셔터, 워프 게이트 선택 및 하이퍼스페이스 워프 연출 |
| `src/progression/` | `inventory.lua` | 하드포인트 슬롯 장착, 리그 소켓, 효과 병합, 중량 과적·출격 검증, 로드아웃 저장 |
| `src/progression/` | `tech_tree.lua` | 뉴트럴 코어 테크트리 상태(목업), 궤도 경로 샘플링 및 전장의 안개 탐색 |
| `src/data/` | `chassis_data.lua` | 기체 섀시별 기본 스탯 및 5종 하드포인트 슬롯 구성 정의 |
| `src/data/` | `modules_data.lua` | 5종 카테고리 모듈의 소켓 수, 스탯, 효과 descriptor, 태그, SFX·등급·아이콘 정의 |
| `src/data/` | `module_effects.lua` | 모듈 및 소켓 리그의 데이터 기반 효과 병합·스탯 해석 파이프라인 |
| `src/data/` | `rigs_data.lua` | 인런 모듈 소켓 튜닝용 리그(Rig) 정의 (스트라이커 테크트리 리그 포함) |
| `src/data/` | `tech_tree_data.lua` | 뉴트럴 코어 영구 성장 테크트리 데이터 |
| `src/data/` | `rarity.lua` | 4단계 등급(`NORMAL`/`UNCOMMON`/`RARE`/`LEGENDARY`) 및 색상 팔레트 |
| `src/ui/` | `hud.lua` | 전투 원형 HUD(자원·근접 페이드·커패시터/오버드라이브) |
| `src/ui/` | `hud_shaders.lua` | 전투 HUD 실드/아머 구름 GLSL 셰이더(`ArcCloud`) 및 선체 강철 셀(`HullSteel`) 렌더러 |
| `src/ui/` | `hud_weapons.lua` | HUD 외곽 무기 쿨다운·충전 게이지 수집 및 전기 아크 호 렌더러 |
| `src/ui/` | `boss_hud.lua` | 상단 보스 체력 바, 지연 트레일 게이지 및 인트로 배너 |
| `src/ui/` | `fever_bar.lua` | 상단 중앙 웨이브 모션 피버 게이지 |
| `src/ui/` | `warp_hud.lua` | 워프 게이트 선택 텔레메트리 HUD |
| `src/ui/` | `wave_banner.lua` | `WAVE #N` 배너 연출 |
| `src/ui/` | `replay_bar.lua` | 리플레이 하단 진행 바 및 재생 위치 플레어 |
| `src/ui/` | `theme.lua` | UI 공용 색상 토큰, 이징 및 그라데이션 메시 헬퍼 |
| `src/ui/` | `widgets.lua` | 사각형 히트 테스트, 줄바꿈 텍스트 높이, 스탯 포맷, 상태 마크 및 키캡 공용 UI 위젯 |
| `src/ui/` | `title_screen.lua` | 타이틀 화면 렌더러 및 인트로·워프 전환 모션 |
| `src/ui/` | `title_demo.lua` | 타이틀 배경 실시간 AI 전투 데모(아머리 기체·소환체 연동) |
| `src/ui/` | `menu.lua` | 공통 패널·버튼·슬라이더 메뉴 레이아웃 및 마우스 히트 테스트 |
| `src/ui/` | `settings_controller.lua` | 화면 모드·해상도·언어·폰트·음량·세이브 초기화 설정 메뉴 컨트롤러 |
| `src/ui/` | `armory_ui.lua` | 섀시 전환, 슬롯 조립, 스펙 텔레메트리, 모듈 설명 및 출격 검증 아머리 UI |
| `src/ui/` | `armory_panels.lua` | 아머리 좌측 어셈블리 개요, 부품 카탈로그 카드 및 파트 스펙 패널 렌더러 |
| `src/ui/` | `armory_spec.lua` | 아머리 우측 함선 텔레메트리(`SHIP SPEC`), 델타 바 및 하단 출격 준비도 덱 |
| `src/ui/` | `armory_fx.lua` | 아머리 3D 원근 패널 투영, 프로스티드 글래스 블러 셰이더 및 그리드 배경 |
| `src/ui/` | `part_spec_view.lua` | 아머리·테크트리 공용 모듈/리그 스펙 행 빌더, 태그 스트립 및 헤더 렌더러 |
| `src/ui/` | `tech_tree_ui.lua` | 아머리 내 3D 기울어진 홀로그램 테크트리 궤도 렌더러 및 동적 스펙 호버 인스펙터 |
| `src/ui/` | `inventory_ui.lua` | 전투 중 로드아웃 점검 및 리그 소켓 장착 오버레이(`Tab`/`I`, 호환 우선 정렬·필터·스크롤, 호버 파트/리그 스펙 패널 및 장착·해제 스탯 비교 미리보기, 테스트용 전 리그 지급) |
| `src/visual/` | `battle_scene.lua` | 인게임·리플레이 공용 전투 씬 렌더러 및 확장 레이어 레지스트리 |
| `src/visual/` | `stage_background.lua` | 레벨별 성운 셰이더 배경, 패럴랙스 및 워프 연출 |
| `src/visual/` | `starfield.lua` | 다층 패럴랙스 별빛 필드 및 부스트/워프 스트리밍 |
| `src/audio/` | `sfx.lua` | 효과음 큐, 폴리포니 풀, 무기·피격 SFX 제어 및 리플레이 훅 |
| `src/audio/` | `bgm.lua` | 레벨별 배경음악 루프 및 화면 상태 연동 제어 |
| `src/audio/` | `audio_settings.lua` | 전체·BGM·효과음 음량 배율, 지각 곡선 적용 및 오디오 설정 저장 |
| `src/replay/` | `replay.lua` | 레이어 스냅샷 녹화, 하이라이트 추출 및 인게임 1:1 리플레이 재생 |
| `src/replay/` | `replay_export.lua` | 리플레이 오프라인 프레임 렌더링, WAV 믹싱 및 FFmpeg MP4 내보내기 |
