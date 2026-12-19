using System;
using System.Collections.Generic;
using SpaceGladiator.Core;

namespace SpaceGladiator.Sim
{
    public sealed class WarpRewardSpec
    {
        public string Id;
        public string ShortLabel;
        public string TitleEn;
        public string TitleKo;
        public string SubtitleEn;
        public string SubtitleKo;
        public float R, G, B;
    }

    public sealed class WarpGateState
    {
        public int Index;
        public string Edge; // "top", "bottom", "left", "right" (Unity +Y Up)
        public Vec2 Position;
        public Vec2 OutwardDir;
        public float Angle;
        public float Width = 116f;
        public WarpRewardSpec Reward;
    }

    public struct WarpStreak
    {
        public float Nx;
        public float Ny;
        public float Depth;
        public float Length;
        public float Thickness;
    }

    /// <summary>
    /// Stage clear shutters, boundary warp gates (with opposite-seam wrap protection),
    /// and hyperspace transit curves matching src/progression/stage_transition.lua.
    /// </summary>
    public sealed class StageTransitionState
    {
        public const float ClearHoldDuration = 1.25f;
        public const float ShutterCloseDuration = 0.75f;
        public const float ClearTotalDuration = ClearHoldDuration + ShutterCloseDuration;
        public const float ShutterOpenDuration = 0.55f;
        public const float WarpDuration = 2.40f;
        public const float EntryWarpDuration = 2.95f;
        public const float WarpAlignSpeed = 7.5f;
        public const float WarpAlignMin = 0.08f;
        public const float WarpAlignMax = 0.50f;
        public const int GateCount = 3;
        public const float GateWidth = 116f;
        public const float GateTriggerDepth = 48f;

        private readonly WarpRewardSpec[] _defaultRewards =
        {
            new WarpRewardSpec { Id = "weapon_module", ShortLabel = "WEAPON+", TitleEn = "Rare Weapon Module", TitleKo = "희귀 무기 모듈", SubtitleEn = "Extra weapon · +30 Coins", SubtitleKo = "추가 무기 보급 · 코인 +30", R = 0.98f, G = 0.56f, B = 0.24f },
            new WarpRewardSpec { Id = "rig_supply", ShortLabel = "RIG+", TitleEn = "Rare Rig Supply", TitleKo = "희귀 리그 보급", SubtitleEn = "Extra rig · +30 Coins", SubtitleKo = "추가 리그 보급 · 코인 +30", R = 0.44f, G = 0.94f, B = 1.00f },
            new WarpRewardSpec { Id = "defense_module", ShortLabel = "DEFENSE+", TitleEn = "Defense / Thruster", TitleKo = "방어·추진 모듈", SubtitleEn = "Shield +350 immediate", SubtitleKo = "실드 +350 즉시 회복", R = 0.36f, G = 0.78f, B = 1.00f },
            new WarpRewardSpec { Id = "coin_jackpot", ShortLabel = "GP x1.5", TitleEn = "Gladiator x1.5", TitleKo = "글래디에이터 x1.5", SubtitleEn = "Next stage GP x1.5", SubtitleKo = "다음 스테이지 정산 GP 1.5배", R = 1.00f, G = 0.84f, B = 0.32f },
            new WarpRewardSpec { Id = "hull_repair", ShortLabel = "REPAIR+", TitleEn = "Emergency Hull Repair", TitleKo = "긴급 선체 정비", SubtitleEn = "Shield & Armor 100% · Hull +1", SubtitleKo = "실드·장갑 100% · 선체 +1", R = 0.44f, G = 0.96f, B = 0.66f }
        };

        // Shutter / Clear state
        public bool ClearBannerActive { get; private set; }
        public float ClearElapsed { get; private set; }
        public string ClearReason { get; private set; }
        public int ClearedStageNumber { get; private set; }

        public bool ShutterOpening { get; private set; }
        public float ShutterOpenElapsed { get; private set; }

        // Warp Gates state
        public bool GatesActive { get; private set; }
        public float GatesAge { get; private set; }
        public float GatesReadyDelay { get; private set; } = 0.25f;
        public List<WarpGateState> Gates { get; } = new List<WarpGateState>(GateCount);
        private float _arenaW = ArenaBounds.BaseWidth;
        private float _arenaH = ArenaBounds.BaseHeight;
        private bool _blockTop, _blockBottom, _blockLeft, _blockRight;
        private Vec2? _lastShipPos;

        // Hyperspace Warp Flight state
        public bool WarpActive { get; private set; }
        public bool IsEntryWarp { get; private set; }
        public int NextStageNumber { get; private set; } = 1;
        public WarpGateState SelectedGate { get; private set; }
        public float WarpElapsed { get; private set; }
        public float AlignDuration { get; private set; }
        public float ActiveWarpDuration { get; private set; } = WarpDuration;
        public float TotalWarpDuration => AlignDuration + ActiveWarpDuration;
        public string WarpPhase { get; private set; } = "done"; // "align", "warp", "done"
        public float WarpSpeedFactorValue { get; private set; }
        public Vec2 WarpStartPos { get; private set; }
        public float WarpStartAngle { get; private set; }
        public float WarpAngleDiff { get; private set; }
        public float WarpAngle { get; private set; }
        public Vec2 WarpDir { get; private set; }
        public float EntrySpeed { get; private set; } = 180f;
        public List<WarpStreak> Streaks { get; } = new List<WarpStreak>(64);

        public float ClearCloseProgress
        {
            get
            {
                if (!ClearBannerActive || ClearElapsed <= ClearHoldDuration) return 0f;
                return MathUtil.Clamp((ClearElapsed - ClearHoldDuration) / MathF.Max(1e-6f, ShutterCloseDuration), 0f, 1f);
            }
        }

        public float ShutterClosure
        {
            get
            {
                if (ClearBannerActive) return EaseInOutCubic(ClearCloseProgress);
                if (ShutterOpening)
                {
                    float t = MathUtil.Clamp(ShutterOpenElapsed / MathF.Max(1e-6f, ShutterOpenDuration), 0f, 1f);
                    float f = 1f - t;
                    float easeOut = 1f - f * f * f;
                    return 1f - easeOut;
                }
                return 0f;
            }
        }

        public void Reset()
        {
            ClearBannerActive = false;
            ClearElapsed = 0f;
            ShutterOpening = false;
            ShutterOpenElapsed = 0f;
            GatesActive = false;
            GatesAge = 0f;
            Gates.Clear();
            WarpActive = false;
            WarpElapsed = 0f;
            WarpPhase = "done";
            WarpSpeedFactorValue = 0f;
            Streaks.Clear();
            _lastShipPos = null;
            _blockTop = _blockBottom = _blockLeft = _blockRight = false;
        }

        public void BeginStageClear(StageManager stage)
        {
            ClearBannerActive = true;
            ClearElapsed = 0f;
            ClearedStageNumber = stage?.Number ?? 1;
            ClearReason = stage?.ClearReason ?? "ALL HOSTILES CLEARED";
        }

        public bool UpdateStageClear(float dt)
        {
            if (!ClearBannerActive || dt <= 0f) return false;
            ClearElapsed += dt;
            if (ClearElapsed >= ClearTotalDuration)
            {
                ClearElapsed = ClearTotalDuration;
                ClearBannerActive = false;
                return true;
            }
            return false;
        }

        public void BeginShutterOpen()
        {
            ShutterOpening = true;
            ShutterOpenElapsed = 0f;
        }

        public bool UpdateShutterOpen(float dt)
        {
            if (!ShutterOpening || dt <= 0f) return false;
            ShutterOpenElapsed += dt;
            if (ShutterOpenElapsed >= ShutterOpenDuration)
            {
                ShutterOpenElapsed = ShutterOpenDuration;
                ShutterOpening = false;
                return true;
            }
            return false;
        }

        public void GenerateWarpGates(float arenaW, float arenaH, Xoshiro128StarStar rng)
        {
            _arenaW = arenaW;
            _arenaH = arenaH;
            Gates.Clear();
            GatesActive = true;
            GatesAge = 0f;
            _lastShipPos = null;
            _blockTop = _blockBottom = _blockLeft = _blockRight = false;

            int[] edgeOrder = { 0, 1, 2, 3 };
            Shuffle(edgeOrder, rng);
            int[] rewardOrder = { 0, 1, 2, 3, 4 };
            Shuffle(rewardOrder, rng);

            for (int i = 0; i < GateCount; i++)
            {
                int edgeIdx = edgeOrder[i];
                WarpRewardSpec reward = _defaultRewards[rewardOrder[i]];
                float t = 0.24f + (rng?.NextFloat() ?? 0.5f) * 0.52f;

                string edgeName;
                Vec2 pos;
                Vec2 dir;
                float angle;

                // Unity +Y Up, CCW coords: top = arenaH, bottom = 0, left = 0, right = arenaW
                switch (edgeIdx)
                {
                    case 0: // top
                        edgeName = "top";
                        pos = new Vec2(t * arenaW, arenaH);
                        dir = new Vec2(0f, 1f);
                        angle = MathUtil.Pi * 0.5f;
                        break;
                    case 1: // bottom
                        edgeName = "bottom";
                        pos = new Vec2(t * arenaW, 0f);
                        dir = new Vec2(0f, -1f);
                        angle = 3f * MathUtil.Pi * 0.5f;
                        break;
                    case 2: // left
                        edgeName = "left";
                        pos = new Vec2(0f, t * arenaH);
                        dir = new Vec2(-1f, 0f);
                        angle = MathUtil.Pi;
                        break;
                    default: // right
                        edgeName = "right";
                        pos = new Vec2(arenaW, t * arenaH);
                        dir = new Vec2(1f, 0f);
                        angle = 0f;
                        break;
                }

                Gates.Add(new WarpGateState
                {
                    Index = i + 1,
                    Edge = edgeName,
                    Position = pos,
                    OutwardDir = dir,
                    Angle = angle,
                    Width = GateWidth,
                    Reward = reward
                });
            }
        }

        public WarpGateState UpdateAndCheckGateTrigger(float dt, ShipState ship)
        {
            if (!GatesActive || dt <= 0f) return null;
            GatesAge += dt;
            if (ship == null) return null;

            Vec2 prev = _lastShipPos ?? ship.PrevPosition;
            bool wrappedThisStep = false;

            float dy = ship.Position.Y - prev.Y;
            if (dy < -_arenaH * 0.5f) { _blockBottom = true; wrappedThisStep = true; }
            else if (dy > _arenaH * 0.5f) { _blockTop = true; wrappedThisStep = true; }

            float dx = ship.Position.X - prev.X;
            if (dx < -_arenaW * 0.5f) { _blockLeft = true; wrappedThisStep = true; }
            else if (dx > _arenaW * 0.5f) { _blockRight = true; wrappedThisStep = true; }

            if (ship.Position.Y >= _arenaH - GateTriggerDepth && ship.WrapVelocity.Y < 0f) _blockTop = true;
            if (ship.Position.Y <= GateTriggerDepth && ship.WrapVelocity.Y > 0f) _blockBottom = true;
            if (ship.Position.X <= GateTriggerDepth && ship.WrapVelocity.X > 0f) _blockLeft = true;
            if (ship.Position.X >= _arenaW - GateTriggerDepth && ship.WrapVelocity.X < 0f) _blockRight = true;

            if (_blockTop && ship.Position.Y < _arenaH - GateTriggerDepth) _blockTop = false;
            if (_blockBottom && ship.Position.Y > GateTriggerDepth) _blockBottom = false;
            if (_blockLeft && ship.Position.X > GateTriggerDepth) _blockLeft = false;
            if (_blockRight && ship.Position.X < _arenaW - GateTriggerDepth) _blockRight = false;

            _lastShipPos = ship.Position;

            if (GatesAge < GatesReadyDelay || wrappedThisStep) return null;

            Vec2 wVel = ship.WorldVelocity;
            for (int i = 0; i < Gates.Count; i++)
            {
                var gate = Gates[i];
                bool blocked = gate.Edge switch
                {
                    "top" => _blockTop,
                    "bottom" => _blockBottom,
                    "left" => _blockLeft,
                    _ => _blockRight
                };
                if (blocked) continue;

                float dist = gate.Edge switch
                {
                    "top" => _arenaH - ship.Position.Y,
                    "bottom" => ship.Position.Y,
                    "left" => ship.Position.X,
                    _ => _arenaW - ship.Position.X
                };
                float lateral = (gate.Edge == "top" || gate.Edge == "bottom")
                    ? MathF.Abs(ship.Position.X - gate.Position.X)
                    : MathF.Abs(ship.Position.Y - gate.Position.Y);

                float halfSpan = gate.Width * 0.5f + 18f;
                if (dist <= GateTriggerDepth && lateral <= halfSpan)
                {
                    float approach = Vec2.Dot(ship.Velocity, gate.OutwardDir);
                    float wApproach = Vec2.Dot(wVel, gate.OutwardDir);
                    if (approach > 1e-3f && wApproach > 1e-3f)
                    {
                        GatesActive = false;
                        return gate;
                    }
                }
            }
            return null;
        }

        public static int ApplyRewardOnArrival(WarpRewardSpec reward, ShipState ship)
        {
            if (reward == null) return 0;
            if (reward.Id == "weapon_module" || reward.Id == "rig_supply") return 30;
            if (reward.Id == "defense_module")
            {
                ship?.RestoreVitals(shieldDelta: 350f);
                return 0;
            }
            if (reward.Id == "hull_repair")
            {
                ship?.RestoreVitals(fullShield: true, fullArmor: true, hullDelta: 1);
                return 0;
            }
            return 0;
        }

        public void BeginGateWarp(WarpGateState gate, int nextStageNumber, ShipState ship, Xoshiro128StarStar rng, SimEventBuffer events = null)
        {
            SelectedGate = gate;
            IsEntryWarp = false;
            NextStageNumber = Math.Max(2, nextStageNumber);
            WarpActive = true;
            WarpElapsed = 0f;

            float startAng = MathUtil.PositiveMod(ship?.Angle ?? gate?.Angle ?? (MathUtil.Pi * 0.5f), MathUtil.Tau);
            Vec2 v = ship?.Velocity ?? Vec2.Zero;
            float spd = v.Length;
            Vec2 dir;
            float warpAng;

            if (spd > 1e-3f)
            {
                dir = v / spd;
                warpAng = MathUtil.PositiveMod(dir.ToAngle(), MathUtil.Tau);
            }
            else if (ship != null && ship.WorldVelocity.Length > 1e-3f)
            {
                spd = ship.WorldVelocity.Length;
                dir = ship.WorldVelocity / spd;
                warpAng = MathUtil.PositiveMod(dir.ToAngle(), MathUtil.Tau);
            }
            else
            {
                warpAng = gate?.Angle ?? startAng;
                dir = Vec2.FromAngle(warpAng);
            }

            float diff = MathUtil.ShortestAngleDiff(startAng, warpAng);
            float absDiff = MathF.Abs(diff);
            AlignDuration = absDiff > 1e-3f
                ? MathUtil.Clamp(WarpAlignMin + absDiff / WarpAlignSpeed, WarpAlignMin, WarpAlignMax)
                : 0f;
            ActiveWarpDuration = WarpDuration;
            WarpPhase = AlignDuration > 0f ? "align" : "warp";
            WarpStartPos = ship?.Position ?? new Vec2(_arenaW * 0.5f, _arenaH * 0.5f);
            WarpStartAngle = startAng;
            WarpAngleDiff = diff;
            WarpAngle = warpAng;
            WarpDir = dir;
            EntrySpeed = MathF.Max(42f, spd);
            WarpSpeedFactorValue = 0f;

            BuildStreaks(rng);
            events?.Emit(SimEventType.WarpStart, WarpStartPos);
        }

        public void BeginEntryWarp(Vec2 startPos, float startAngle, Vec2 startVel, ArenaBounds arena, Xoshiro128StarStar rng, SimEventBuffer events = null)
        {
            GatesActive = false;
            ClearBannerActive = false;
            ShutterOpening = false;
            WarpActive = true;
            IsEntryWarp = true;
            WarpPhase = "warp";
            AlignDuration = 0f;
            WarpElapsed = 0f;
            NextStageNumber = 1;
            WarpStartPos = startPos;
            WarpStartAngle = MathUtil.PositiveMod(startAngle, MathUtil.Tau);
            WarpAngle = WarpStartAngle;
            WarpAngleDiff = 0f;
            WarpDir = Vec2.FromAngle(WarpAngle);
            float spd = startVel.Length;
            EntrySpeed = MathF.Max(140f, spd);
            WarpSpeedFactorValue = 0.78f;
            ActiveWarpDuration = EntryWarpDuration;
            BuildStreaks(rng);
            events?.Emit(SimEventType.WarpStart, WarpStartPos);
        }

        public bool UpdateWarp(float dt, ShipState ship, TurretState turret, ArenaBounds arena, SimEventBuffer events = null)
        {
            if (!WarpActive || dt <= 0f) return false;
            WarpElapsed += dt;

            if (WarpElapsed < AlignDuration)
            {
                WarpPhase = "align";
                WarpSpeedFactorValue = 0f;
                float t = EaseInOutCubic(WarpElapsed / MathF.Max(1e-6f, AlignDuration));
                float curAng = MathUtil.PositiveMod(WarpStartAngle + WarpAngleDiff * t, MathUtil.Tau);
                float alignSpd = MathF.Max(42f, EntrySpeed * (1f - 0.35f * t));
                ship?.SetWarpPose(null, curAng, WarpDir * alignSpd, WarpDir, 0f, false);
                if (turret != null)
                {
                    float td = MathUtil.ShortestAngleDiff(turret.Angle, WarpAngle);
                    float lim = turret.TurnSpeed * dt;
                    turret.Angle = MathUtil.PositiveMod(turret.Angle + MathUtil.Clamp(td, -lim, lim), MathUtil.Tau);
                }
                return false;
            }

            WarpPhase = "warp";
            float activeDur = IsEntryWarp ? EntryWarpDuration : ActiveWarpDuration;
            float p = MathUtil.Clamp((WarpElapsed - AlignDuration) / MathF.Max(1e-6f, activeDur), 0f, 1f);
            float sf = IsEntryWarp ? ComputeEntrySpeedFactor(p) : ComputeWarpSpeedFactor(p);
            WarpSpeedFactorValue = sf;

            float aw = MathF.Max(1f, arena?.Width ?? 1280f);
            float ah = MathF.Max(1f, arena?.Height ?? 720f);
            float normScale = MathF.Sqrt(aw * ah);
            for (int i = 0; i < Streaks.Count; i++)
            {
                var st = Streaks[i];
                float travelPx = (0.18f + 3.2f * sf) * dt * st.Depth * normScale;
                st.Nx = MathUtil.PositiveMod(st.Nx - WarpDir.X * (travelPx / aw), 1f);
                st.Ny = MathUtil.PositiveMod(st.Ny - WarpDir.Y * (travelPx / ah), 1f);
                Streaks[i] = st;
            }

            if (ship != null)
            {
                float visSpd = 42f + (MathF.Max(42f, ship.MaxSpeed) - 42f) * sf;
                Vec2? overridePos = IsEntryWarp
                    ? Vec2.Lerp(WarpStartPos, new Vec2(aw * 0.5f, ah * 0.5f), EaseInOutCubic(p))
                    : (Vec2?)null;
                ship.SetWarpPose(overridePos, WarpAngle, WarpDir * visSpd, WarpDir, sf, sf > 0.05f);
            }
            if (turret != null)
            {
                float td = MathUtil.ShortestAngleDiff(turret.Angle, WarpAngle);
                float lim = turret.TurnSpeed * dt;
                turret.Angle = MathUtil.PositiveMod(turret.Angle + MathUtil.Clamp(td, -lim, lim), MathUtil.Tau);
            }

            if (WarpElapsed >= (AlignDuration + activeDur))
            {
                WarpElapsed = AlignDuration + activeDur;
                WarpPhase = "done";
                WarpActive = false;
                IsEntryWarp = false;
                WarpSpeedFactorValue = 0f;
                Streaks.Clear();
                Vec2 center = new Vec2(aw * 0.5f, ah * 0.5f);
                ship?.FinishWarpPose(center, WarpAngle, 42f);
                if (turret != null) turret.Angle = WarpAngle;
                events?.Emit(SimEventType.WarpArrive, center, NextStageNumber);
                return true;
            }

            return false;
        }

        public static float ComputeWarpSpeedFactor(float p)
        {
            p = MathUtil.Clamp(p, 0f, 1f);
            if (p < 0.24f) return 0.14f + 0.86f * EaseInOutCubic(p / 0.24f);
            if (p < 0.58f) return 1.0f;
            float decel = MathUtil.Clamp((p - 0.58f) / 0.42f, 0f, 1f);
            return MathF.Pow(MathF.Max(0f, 1f - decel), 2.4f);
        }

        public static float ComputeEntrySpeedFactor(float p)
        {
            p = MathUtil.Clamp(p, 0f, 1f);
            if (p < 0.14f) return 0.78f + 0.22f * (1f - MathF.Pow(1f - p / 0.14f, 3f));
            if (p < 0.42f) return 1.0f;
            float decel = MathUtil.Clamp((p - 0.42f) / 0.58f, 0f, 1f);
            return MathF.Pow(MathF.Max(0f, 1f - decel), 2.2f);
        }

        private void BuildStreaks(Xoshiro128StarStar rng)
        {
            Streaks.Clear();
            for (int i = 0; i < 96; i++)
            {
                Streaks.Add(new WarpStreak
                {
                    Nx = rng?.NextFloat() ?? ((i * 0.618f) % 1f),
                    Ny = rng?.NextFloat() ?? ((i * 0.381f) % 1f),
                    Depth = 0.35f + (rng?.NextFloat() ?? 0.5f) * 0.85f,
                    Length = 90f + (rng?.NextFloat() ?? 0.5f) * 210f,
                    Thickness = 1.0f + (rng?.NextFloat() ?? 0.5f) * 1.5f
                });
            }
        }

        private static float EaseInOutCubic(float t)
        {
            t = MathUtil.Clamp(t, 0f, 1f);
            if (t < 0.5f) return 4f * t * t * t;
            float f = -2f * t + 2f;
            return 1f - (f * f * f) * 0.5f;
        }

        private static void Shuffle(int[] arr, Xoshiro128StarStar rng)
        {
            for (int i = arr.Length - 1; i > 0; i--)
            {
                int j = rng != null ? rng.RangeInt(0, i + 1) : (i % 2);
                (arr[i], arr[j]) = (arr[j], arr[i]);
            }
        }
    }
}
