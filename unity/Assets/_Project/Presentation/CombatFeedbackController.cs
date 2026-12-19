using System;
using System.Collections.Generic;
using SpaceGladiator.Core;
using SpaceGladiator.Sim;

namespace SpaceGladiator.Presentation
{
    /// <summary>
    /// Ports src/combat/feedback.lua: hull-hit hitstop, impact camera shake,
    /// red hull flash overlay, and low-shield / low-armor warning states & alerts.
    /// </summary>
    public sealed class CombatFeedbackController
    {
        public const float HullHitstopDuration = 0.085f;
        public const float HullFlashDuration = 0.34f;
        public const float HitShakeAmp = 5.0f;
        public const float HitShakeDuration = 0.16f;
        public const float HullShakeAmp = 16.0f;
        public const float HullShakeDuration = 0.40f;
        public const float LowShieldThreshold = 0.30f;
        public const float LowArmorThreshold = 0.30f;
        public const float LowArmorShieldSuppressThreshold = 0.10f;
        public const float LowArmorAlertInterval = 3.2f;

        private float _hitstopTimer;
        private float _shakeTimer;
        private float _shakeDuration = 0.1f;
        private float _shakeAmplitude;
        private float _hullFlashTimer;
        private float _time;
        private float _lowArmorCooldown;
        private bool _wasLowShield;
        private readonly Xoshiro128StarStar _rng = new Xoshiro128StarStar(0xF33DBACCu);

        public bool IsHitstopped => _hitstopTimer > 0f;
        public float HitstopRemaining => _hitstopTimer;
        public Vec2 ShakeOffset { get; private set; }
        public float HullFlashAlpha => _hullFlashTimer > 0f ? MathUtil.Clamp(_hullFlashTimer / HullFlashDuration, 0f, 1f) * 0.42f : 0f;
        public float HullFlashRatio => _hullFlashTimer > 0f ? MathUtil.Clamp(_hullFlashTimer / HullFlashDuration, 0f, 1f) : 0f;
        public float LowArmorAura { get; private set; }
        public bool LowShieldWarning { get; private set; }
        public bool LowArmorWarning { get; private set; }
        public bool ShouldPlayLowShieldAlert { get; private set; }
        public bool ShouldPlayLowArmorAlert { get; private set; }

        public void Reset()
        {
            _hitstopTimer = 0f;
            _shakeTimer = 0f;
            _shakeDuration = 0.1f;
            _shakeAmplitude = 0f;
            _hullFlashTimer = 0f;
            _lowArmorCooldown = 0f;
            _wasLowShield = false;
            LowArmorAura = 0f;
            ShakeOffset = Vec2.Zero;
            LowShieldWarning = false;
            LowArmorWarning = false;
            ShouldPlayLowShieldAlert = false;
            ShouldPlayLowArmorAlert = false;
        }

        public void ProcessEvents(ReadOnlySpan<SimEvent> events)
        {
            for (int i = 0; i < events.Length; i++)
            {
                ProcessSingleEvent(events[i]);
            }
        }

        private void ProcessSingleEvent(SimEvent ev)
        {
            switch (ev.Type)
            {
                case SimEventType.HitShield:
                case SimEventType.HitArmor:
                    TriggerShake(HitShakeAmp, HitShakeDuration);
                    break;
                case SimEventType.HitHull:
                    TriggerHullHit();
                    break;
                case SimEventType.ShipDestroyed:
                    _hitstopTimer = Math.Max(_hitstopTimer, HullHitstopDuration);
                    TriggerShake(16.0f, 0.40f);
                    _hullFlashTimer = HullFlashDuration;
                    break;
            }
        }

        public void TriggerHullHit()
        {
            _hitstopTimer = Math.Max(_hitstopTimer, HullHitstopDuration);
            _hullFlashTimer = HullFlashDuration;
            TriggerShake(HullShakeAmp, HullShakeDuration);
        }

        public void TriggerShake(float amplitude, float duration)
        {
            if (duration <= 0f || amplitude <= 0f) return;
            if (amplitude >= _shakeAmplitude || _shakeTimer <= 0f)
            {
                _shakeAmplitude = amplitude;
                _shakeDuration = duration;
            }
            _shakeTimer = Math.Max(_shakeTimer, duration);
        }

        public void Update(float realDt, ShipState ship)
        {
            float dt = Math.Max(0f, realDt);
            _time += dt;
            ShouldPlayLowShieldAlert = false;
            ShouldPlayLowArmorAlert = false;

            bool wasHitstopped = _hitstopTimer > 0f;
            if (_hitstopTimer > 0f)
            {
                _hitstopTimer = Math.Max(0f, _hitstopTimer - dt);
            }
            if (_hullFlashTimer > 0f && !wasHitstopped)
            {
                _hullFlashTimer = Math.Max(0f, _hullFlashTimer - dt);
            }
            if (_lowArmorCooldown > 0f)
            {
                _lowArmorCooldown = Math.Max(0f, _lowArmorCooldown - dt);
            }

            if (_shakeTimer > 0f)
            {
                if (_hitstopTimer <= 0f)
                    _shakeTimer = Math.Max(0f, _shakeTimer - dt);
                float ratio = _shakeDuration > 0f ? MathUtil.Clamp(_shakeTimer / _shakeDuration, 0f, 1f) : 0f;
                float currentAmp = _shakeAmplitude * ratio * ratio;
                float sx = (MathF.Sin(_time * 73f) * 0.65f + MathF.Cos(_time * 131f) * 0.35f) * currentAmp;
                float sy = (MathF.Cos(_time * 89f) * 0.65f + MathF.Sin(_time * 113f) * 0.35f) * currentAmp;
                ShakeOffset = new Vec2(sx, sy);
            }
            else
            {
                _shakeAmplitude = 0f;
                ShakeOffset = Vec2.Zero;
            }

            if (ship == null || ship.IsDestroyed)
            {
                LowShieldWarning = false;
                LowArmorWarning = false;
                _wasLowShield = false;
                _lowArmorCooldown = 0f;
                if (LowArmorAura > 0f)
                {
                    LowArmorAura *= MathF.Max(0f, 1f - MathF.Min(1f, dt * 3.5f));
                    if (LowArmorAura < 0.005f) LowArmorAura = 0f;
                }
                return;
            }

            float shieldRatio = ship.MaxShield > 0f ? MathUtil.Clamp(ship.Shield / ship.MaxShield, 0f, 1f) : 1f;
            float armorRatio = ship.MaxArmor > 0f ? MathUtil.Clamp(ship.Armor / ship.MaxArmor, 0f, 1f) : 1f;

            // Low-armor hysteresis: activate only when shield == 0; stay active until shield >= 10%
            bool wasLowArmor = LowArmorWarning;
            bool shieldDepleted = ship.MaxShield <= 0f || ship.Shield <= 0f;
            bool shieldRecovered = ship.MaxShield > 0f && shieldRatio >= LowArmorShieldSuppressThreshold;
            bool allowArmorWarn = wasLowArmor ? !shieldRecovered : shieldDepleted;
            LowArmorWarning = ship.MaxArmor > 0f && armorRatio < LowArmorThreshold && allowArmorWarn;
            if (LowArmorWarning)
            {
                if (_lowArmorCooldown <= 0f)
                {
                    ShouldPlayLowArmorAlert = true;
                    _lowArmorCooldown = LowArmorAlertInterval;
                }
            }
            else
            {
                _lowArmorCooldown = 0f;
            }

            LowShieldWarning = ship.MaxShield > 0f && shieldRatio < LowShieldThreshold;
            if (LowShieldWarning && !_wasLowShield && !ShouldPlayLowArmorAlert)
            {
                ShouldPlayLowShieldAlert = true;
            }
            _wasLowShield = LowShieldWarning;

            float targetAura = LowArmorWarning ? 1f : 0f;
            float auraRate = LowArmorWarning ? 5.0f : 3.5f;
            LowArmorAura += (targetAura - LowArmorAura) * MathF.Min(1f, dt * auraRate);
            if (!LowArmorWarning && LowArmorAura < 0.005f) LowArmorAura = 0f;
        }
    }
}
