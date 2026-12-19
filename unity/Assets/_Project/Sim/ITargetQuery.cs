using System.Collections.Generic;
using SpaceGladiator.Core;

namespace SpaceGladiator.Sim
{
    public struct TargetHitInfo
    {
        public int TargetId;
        public Vec2 HitPosition;
        public float T;
        public bool IsBoss;
    }

    public struct ShotHitInfo
    {
        public int ShotId;
        public Vec2 HitPosition;
        public float T;
    }

    /// <summary>
    /// Decouples SG.Sim weapons and companions from EnemySystem (implemented in Phase 3,
    /// testable via lightweight stubs in Phase 2).
    /// </summary>
    public interface ITargetQuery
    {
        bool TryFindNearestTarget(Vec2 origin, float maxRange, int excludeTargetId, out int targetId, out Vec2 targetPos);
        bool TryFindNearestTargetExcluding(Vec2 origin, float maxRange, HashSet<int> excludeTargetIds, out int targetId, out Vec2 targetPos);
        bool HasTargetWithinTrigger(Vec2 origin, float triggerRadius);
        bool TryFindForwardConeTarget(Vec2 origin, float aimAngle, float coneHalfAngleRad, float maxRange, Vec2 cursorWorld, float cursorPriorityRadius, out int targetId, out Vec2 targetPos);
        bool TryGetTargetPosition(int targetId, out Vec2 pos, out bool alive);

        bool TryFindSegmentHit(Vec2 start, Vec2 end, int excludeTargetId, out TargetHitInfo hit);
        void FindSegmentHitsAll(Vec2 start, Vec2 end, HashSet<int> alreadyHit, List<TargetHitInfo> results);
        void FindCapsuleHitsAll(Vec2 start, Vec2 end, float capsuleRadius, HashSet<int> alreadyHit, List<TargetHitInfo> results);

        void DamageTarget(int targetId, float damage, Vec2 hitPos);
        bool HitArea(Vec2 center, float radius, float damage);
        void ApplyEmp(int targetId, float duration);
        bool ApplyEmpArea(Vec2 center, float radius, float duration);
        void ApplySlowArea(Vec2 center, float radius, float speedMult, float duration);

        void FindShotSegmentHits(Vec2 start, Vec2 end, float radiusBonus, HashSet<int> alreadyHitShots, List<ShotHitInfo> results);
        bool TryFindNearestEnemyShot(Vec2 origin, float maxRadius, out int shotId, out Vec2 shotPos);
        void DamageShot(int shotId, float damage, Vec2 hitPos);
        void DamageShotsArea(Vec2 center, float radius, float damage);
        void ApplyShotSlowArea(Vec2 center, float radius, float speedMult, float duration);
    }
}
