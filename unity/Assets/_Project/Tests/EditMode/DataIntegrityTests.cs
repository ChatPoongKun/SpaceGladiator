using System.IO;
using NUnit.Framework;
using SpaceGladiator.Data;
using UnityEngine;

namespace SpaceGladiator.Tests.EditMode
{
    public sealed class DataIntegrityTests
    {
        private GameDatabase _db;

        [OneTimeSetUp]
        public void SetUp()
        {
            string dataDir = Path.Combine(Application.dataPath, "Resources", "Data");
            _db = GameDatabase.LoadFromDirectory(dataDir);
        }

        [Test]
        public void GameDatabase_PassesCrossFileValidationWithZeroErrors()
        {
            ValidationResult result = GameDataValidator.Validate(_db);
            Assert.That(result.IsValid, Is.True, string.Join("\n", result.Errors));
            Assert.That(result.Warnings.Count, Is.EqualTo(0), string.Join("\n", result.Warnings));
        }

        [Test]
        public void ChassisCatalog_BuildsStrikerHardpoints()
        {
            ChassisDef striker = _db.Chassis.Get("striker");
            Assert.That(striker, Is.Not.Null);
            Assert.That(striker.Locked, Is.False);
            Assert.That(striker.BaseStats, Is.Not.Null);
            Assert.That(striker.BaseStats.MaxShield, Is.EqualTo(200f));

            var slots = _db.Chassis.BuildSlots(striker);
            Assert.That(slots.Count, Is.EqualTo(5));
            Assert.That(slots[0].Id, Is.EqualTo("primary_weapon_1"));
            Assert.That(slots[0].Required, Is.True);
        }

        [Test]
        public void ModuleAndRigCatalog_PreserveDynamicFieldsAndPenalties()
        {
            ModuleDef spread = _db.Modules.Get("spread turret");
            Assert.That(spread, Is.Not.Null);
            Assert.That(spread.Damage, Is.EqualTo(50.0));
            Assert.That(spread.TryGetNumericStat("spreadDeg", out double spreadDeg), Is.True);
            Assert.That(spreadDeg, Is.EqualTo(5.0));

            // Power stat decreases under overload; shotCount stays integer >= 1
            Assert.That(_db.Modules.ApplyOverloadPenalty(spread, "damage", 50.0, 0.2), Is.EqualTo(40.0).Within(1e-6));
            Assert.That(_db.Modules.ApplyOverloadPenalty(spread, "shotCount", 3.0, 0.5), Is.EqualTo(2.0).Within(1e-6));

            // Cost tag stat increases under overload
            ModuleDef missile = _db.Modules.Get("standard missile pod");
            Assert.That(missile, Is.Not.Null);
            Assert.That(_db.Modules.ApplyOverloadPenalty(missile, "baseBatteryCost", 40.0, 0.25), Is.EqualTo(50.0).Within(1e-6));

            // Rig compatibility
            RigDef barrel = _db.Rigs.Get("rig_barrel_extension");
            ModuleDef shield = _db.Modules.Get("small pulse shield");
            Assert.That(barrel, Is.Not.Null);
            Assert.That(shield, Is.Not.Null);
            Assert.That(RigDatabase.IsCompatible(barrel, spread), Is.True);
            Assert.That(RigDatabase.IsCompatible(barrel, shield), Is.False);
        }

        [Test]
        public void EnemyTypesAndTechTrees_UseUnityYUpCcwCoordinates()
        {
            Assert.That(_db.TechTrees.CoordinateSystem, Is.EqualTo("unity_y_up_ccw"));
            Assert.That(_db.EnemyTypes.CoordinateSystem, Is.EqualTo("unity_y_up_ccw"));

            EnemyTypeDef wedge = _db.EnemyTypes.Get("WEDGE");
            Assert.That(wedge, Is.Not.Null);
            // Nose vertex converted from (0, -15) in +Y Down to (0, +15) in +Y Up
            Assert.That(wedge.Vertices[0], Is.EqualTo(0f).Within(1e-4f));
            Assert.That(wedge.Vertices[1], Is.EqualTo(15f).Within(1e-4f));

            Assert.That(_db.Localization.Get("en", "menu.title.launch"), Is.EqualTo("LAUNCH"));
            Assert.That(_db.Localization.Get("ko", "menu.title.launch"), Is.Not.EqualTo("menu.title.launch"));
        }
    }
}
