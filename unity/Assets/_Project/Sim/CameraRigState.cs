using System;
using SpaceGladiator.Core;

namespace SpaceGladiator.Sim
{
    /// <summary>
    /// Camera pullback zoom, boost micro-shake, and quadratic hit-shake controller
    /// matching src/core/camera.lua 1:1.
    /// </summary>
    public sealed class CameraRigState
    {
        public const float BoostZoomOut = 0.025f;
        public const float BoostPanOffset = 5f;
        public const float BoostPullbackRate = 14f;

        public Vec2 Position;
        public float Pullback;
        public float ZoomScale = 1f;
        public float ShakeAmp;
        public float ShakeTimer;
        public float ShakeDuration;
        public float ShakeTime;
        public Vec2 ShakeOffset;

        public CameraRigState(float arenaWidth = ArenaBounds.BaseWidth, float arenaHeight = ArenaBounds.BaseHeight)
        {
            Position = new Vec2(arenaWidth * 0.5f, arenaHeight * 0.5f);
        }

        public void Reset(ArenaBounds arena)
        {
            Position = new Vec2(arena.Width * 0.5f, arena.Height * 0.5f);
            Pullback = 0f;
            ZoomScale = 1f;
            ShakeAmp = 0f;
            ShakeTimer = 0f;
            ShakeDuration = 0f;
            ShakeTime = 0f;
            ShakeOffset = Vec2.Zero;
        }

        public void AddShake(float amplitude, float duration)
        {
            float currentEffective = 0f;
            if (ShakeDuration > 0f && ShakeTimer > 0f)
            {
                float ratio = ShakeTimer / ShakeDuration;
                currentEffective = ShakeAmp * ratio * ratio;
            }
            ShakeAmp = MathF.Max(currentEffective, amplitude);
            ShakeDuration = MathF.Max(duration, ShakeTimer);
            ShakeTimer = ShakeDuration;
        }

        public float ShakeIntensity
        {
            get
            {
                if (ShakeDuration <= 0f || ShakeTimer <= 0f)
                    return 0f;
                float ratio = ShakeTimer / ShakeDuration;
                return MathUtil.Clamp((ShakeAmp * ratio * ratio) / 16f, 0f, 1f);
            }
        }

        public void Update(float dt, ShipState ship, ArenaBounds arena, bool snap = false)
        {
            if (dt < 0f) dt = 0f;

            float targetBoost = ship != null ? MathUtil.Clamp(ship.BoostLevel, 0f, 1f) : 0f;
            if (snap || dt == 0f)
            {
                Pullback = targetBoost;
            }
            else
            {
                float easing = 1f - MathF.Exp(-BoostPullbackRate * dt);
                Pullback += (targetBoost - Pullback) * easing;
            }

            ZoomScale = 1f - BoostZoomOut * Pullback;

            float boostShake = 0f;
            Vec2 boostDir = ship != null ? ship.BoostDir : Vec2.Up;
            if (ship != null && ship.BoostDuration > 0f && ship.BoostRemaining > 0f)
            {
                float age = ship.BoostDuration - ship.BoostRemaining;
                if (age >= 0f && age < 0.16f)
                    boostShake = MathF.Sin(age * 95f) * MathF.Max(0f, 1f - age / 0.16f) * 5f;
            }

            Vec2 hitShake = UpdateShake(dt);
            Vec2 perp = new Vec2(-boostDir.Y, boostDir.X);
            Vec2 center = new Vec2(arena.Width * 0.5f, arena.Height * 0.5f);
            Position = center + boostDir * (Pullback * BoostPanOffset) + perp * boostShake + hitShake;
        }

        private Vec2 UpdateShake(float dt)
        {
            ShakeTime += dt;
            if (ShakeTimer > 0f)
            {
                ShakeTimer = MathF.Max(0f, ShakeTimer - dt);
            }

            if (ShakeTimer <= 0f || ShakeDuration <= 0f || ShakeAmp <= 0f)
            {
                ShakeAmp = 0f;
                ShakeOffset = Vec2.Zero;
                return Vec2.Zero;
            }

            float ratio = ShakeTimer / ShakeDuration;
            float mag = ShakeAmp * ratio * ratio;
            float t = ShakeTime;
            ShakeOffset = new Vec2(
                (MathF.Sin(t * 73f) * 0.65f + MathF.Cos(t * 131f) * 0.35f) * mag,
                (MathF.Cos(t * 89f) * 0.65f + MathF.Sin(t * 113f) * 0.35f) * mag);
            return ShakeOffset;
        }
    }
}
