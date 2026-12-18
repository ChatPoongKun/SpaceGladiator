using System;
using SpaceGladiator.Core;
using SpaceGladiator.Sim;
using UnityEngine;

namespace SpaceGladiator.Presentation
{
    /// <summary>
    /// Synchronizes an orthographic Unity Camera with SimulationWorld's CameraRigState and ArenaBounds.
    /// </summary>
    [RequireComponent(typeof(Camera))]
    public sealed class ArenaCameraController : MonoBehaviour
    {
        private Camera _camera;

        private void Awake()
        {
            _camera = GetComponent<Camera>();
            _camera.orthographic = true;
        }

        public void Sync(IRenderStateProvider state)
        {
            Sync(state, Vec2.Zero);
        }

        public void Sync(IRenderStateProvider state, Vec2 shakeOffset)
        {
            if (state == null) return;
            if (_camera == null) _camera = GetComponent<Camera>();

            float arenaW = MathF.Max(1f, state.ArenaWidth);
            float arenaH = MathF.Max(1f, state.ArenaHeight);
            float aspect = _camera.aspect > 0.01f ? _camera.aspect : (16f / 9f);
            float targetAspect = arenaW / arenaH;

            float baseHalfHeight = aspect >= targetAspect
                ? arenaH * 0.5f
                : (arenaW * 0.5f) / aspect;

            float zoomScale = state.CameraRig != null ? MathF.Max(0.05f, state.CameraRig.ZoomScale) : 1f;
            _camera.orthographic = true;
            _camera.orthographicSize = baseHalfHeight / zoomScale;

            Vec2 center = state.CameraCenter;
            transform.position = new Vector3(center.X + shakeOffset.X, center.Y + shakeOffset.Y, -10f);
        }

        public Vec2 ScreenToArenaWorld(Vector2 screenPosition)
        {
            if (_camera == null) _camera = GetComponent<Camera>();
            Vector3 world = _camera.ScreenToWorldPoint(new Vector3(screenPosition.x, screenPosition.y, -_camera.transform.position.z));
            return new Vec2(world.x, world.y);
        }
    }
}
