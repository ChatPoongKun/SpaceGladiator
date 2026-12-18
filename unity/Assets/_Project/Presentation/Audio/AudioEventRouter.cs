using System.Collections.Generic;
using SpaceGladiator.Sim;

namespace SpaceGladiator.Presentation.Audio
{
    /// <summary>
    /// Routes simulation events and combat feedback alerts into ProceduralSfxLibrary cues.
    /// </summary>
    public sealed class AudioEventRouter
    {
        private readonly ProceduralSfxLibrary _sfx;

        public AudioEventRouter(ProceduralSfxLibrary sfx)
        {
            _sfx = sfx;
        }

        public void RouteEvents(IReadOnlyList<SimEvent> events, CombatFeedbackController feedback = null)
        {
            if (_sfx == null) return;

            if (events != null)
            {
                for (int i = 0; i < events.Count; i++)
                {
                    RouteSingleEvent(events[i]);
                }
            }

            if (feedback != null)
            {
                if (feedback.ShouldPlayLowShieldAlert) _sfx.Play("low_shield");
                if (feedback.ShouldPlayLowArmorAlert) _sfx.Play("low_armor");
            }
        }

        private void RouteSingleEvent(SimEvent ev)
        {
            switch (ev.Type)
            {
                case SimEventType.BoostStart:
                    _sfx.Play("boost");
                    break;
                case SimEventType.BoostFail:
                    _sfx.Play("boost_fail");
                    break;
                case SimEventType.HitShield:
                    _sfx.Play("player_hit_shield");
                    break;
                case SimEventType.HitArmor:
                    _sfx.Play("player_hit_armor");
                    break;
                case SimEventType.HitHull:
                    _sfx.Play("player_hit_hull");
                    break;
                case SimEventType.ShipDestroyed:
                    _sfx.Play("ship_destroy");
                    break;
                case SimEventType.ProjectileFired:
                    _sfx.Play(ev.Value >= 2f ? "missile" : (ev.Value >= 1f ? "laser" : "projectile"));
                    break;
                case SimEventType.WeaponLowBattery:
                    _sfx.Play("weapon_fail");
                    break;
                case SimEventType.Evasion:
                case SimEventType.GrazeEvasion:
                    _sfx.Play("evasion");
                    break;
                case SimEventType.EnemyKilled:
                    _sfx.Play("enemy_destroy");
                    break;
                case SimEventType.EnemyFired:
                    _sfx.Play(ev.Value >= 2f ? "enemyOrb" : (ev.Value >= 1f ? "enemyLaser" : "enemyProjectile"));
                    break;
                case SimEventType.FeverStart:
                    _sfx.Play("fever_start");
                    break;
                case SimEventType.StageCleared:
                    _sfx.Play("stage_clear");
                    break;
                case SimEventType.WarpStart:
                    _sfx.Play("warp_jump");
                    break;
                case SimEventType.WarpArrive:
                    _sfx.Play("warp_arrive");
                    break;
            }
        }
    }
}
