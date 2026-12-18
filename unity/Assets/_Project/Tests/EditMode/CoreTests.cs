using System;
using NUnit.Framework;
using SpaceGladiator.Core;

namespace SpaceGladiator.Tests.EditMode
{
    public sealed class CoreTests
    {
        [Test]
        public void Vec2_CcwAngleAndRotation_MatchUnityConvention()
        {
            Vec2 right = Vec2.FromAngle(0f);
            Assert.That(right.X, Is.EqualTo(1f).Within(1e-5f));
            Assert.That(right.Y, Is.EqualTo(0f).Within(1e-5f));

            Vec2 up = Vec2.FromAngle(MathUtil.Pi * 0.5f);
            Assert.That(up.X, Is.EqualTo(0f).Within(1e-5f));
            Assert.That(up.Y, Is.EqualTo(1f).Within(1e-5f));

            Vec2 rotated = right.Rotate(MathUtil.Pi * 0.5f);
            Assert.That(rotated.X, Is.EqualTo(0f).Within(1e-5f));
            Assert.That(rotated.Y, Is.EqualTo(1f).Within(1e-5f));
        }

        [Test]
        public void MathUtil_WrappedDiff_ComputesShortestToroidalDelta()
        {
            Assert.That(MathUtil.WrappedDiff(1270f, 10f, 1280f), Is.EqualTo(20f).Within(1e-4f));
            Assert.That(MathUtil.WrappedDiff(10f, 1270f, 1280f), Is.EqualTo(-20f).Within(1e-4f));

            float angleDiff = MathUtil.ShortestAngleDiff(MathUtil.Pi * 0.9f, -MathUtil.Pi * 0.9f);
            Assert.That(angleDiff, Is.EqualTo(MathUtil.Pi * 0.2f).Within(1e-4f));
        }

        [Test]
        public void ArenaBounds_ScaleAndBoundaryOffsets_HandleCenterEdgeAndCorner()
        {
            var arena = new ArenaBounds(1f);
            Assert.That(arena.Width, Is.EqualTo(1280f));
            Assert.That(arena.Height, Is.EqualTo(720f));

            Span<Vec2> offsets = stackalloc Vec2[4];

            int centerCount = arena.GetBoundaryOffsets(new Vec2(640f, 360f), 25f, offsets);
            Assert.That(centerCount, Is.EqualTo(1));
            Assert.That(offsets[0], Is.EqualTo(Vec2.Zero));

            int edgeCount = arena.GetBoundaryOffsets(new Vec2(10f, 360f), 25f, offsets);
            Assert.That(edgeCount, Is.EqualTo(2));
            Assert.That(offsets[1], Is.EqualTo(new Vec2(1280f, 0f)));

            int cornerCount = arena.GetBoundaryOffsets(new Vec2(1270f, 710f), 25f, offsets);
            Assert.That(cornerCount, Is.EqualTo(4));
            Assert.That(offsets[1], Is.EqualTo(new Vec2(-1280f, 0f)));
            Assert.That(offsets[2], Is.EqualTo(new Vec2(0f, -720f)));
            Assert.That(offsets[3], Is.EqualTo(new Vec2(-1280f, -720f)));

            arena.SetScale(ArenaBounds.BossScale);
            Assert.That(arena.Width, Is.EqualTo(1536f));
            Assert.That(arena.Height, Is.EqualTo(864f));
        }

        [Test]
        public void Xoshiro128StarStar_SameSeed_ProducesIdenticalSequence()
        {
            var a = new Xoshiro128StarStar(123456789UL);
            var b = new Xoshiro128StarStar(123456789UL);

            for (int i = 0; i < 64; i++)
            {
                Assert.That(a.NextUInt(), Is.EqualTo(b.NextUInt()));
            }
        }

        [Test]
        public void RingBuffer_OverwritesOldestAndPreservesOrder()
        {
            var ring = new RingBuffer<int>(3);
            ring.Push(10);
            ring.Push(20);
            ring.Push(30);
            ring.Push(40);

            Assert.That(ring.Count, Is.EqualTo(3));
            Assert.That(ring[0], Is.EqualTo(20));
            Assert.That(ring[1], Is.EqualTo(30));
            Assert.That(ring[2], Is.EqualTo(40));
            Assert.That(ring.GetNewest(0), Is.EqualTo(40));
            Assert.That(ring.GetNewest(2), Is.EqualTo(20));
        }

        [Test]
        public void Units_Formatting_MatchesLuaCore()
        {
            Assert.That(Units.FormatKm(600f), Is.EqualTo("60 km"));
            Assert.That(Units.FormatKmPerSec(900f), Is.EqualTo("90 km/s"));
            Assert.That(Units.FormatEnergy(1250), Is.EqualTo("1,250 GJ"));
            Assert.That(Units.FormatEnergy(40, signed: true, compact: true), Is.EqualTo("+40GJ"));
            Assert.That(Units.FormatEnergyRate(120), Is.EqualTo("120 GJ/s"));
            Assert.That(Units.FormatTurnRate(4.5, signed: true), Is.EqualTo("+4.5 rad/s"));
            Assert.That(Units.FormatBrakeRate(2.5), Is.EqualTo("250 %/s"));
            Assert.That(Units.FormatMs(null), Is.EqualTo("--"));
            Assert.That(Units.FormatTurnNote(Math.PI), Is.EqualTo("(1000ms)"));
        }
    }
}
