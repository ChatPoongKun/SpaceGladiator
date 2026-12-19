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
        private float _smoothedHalfHeight = -1f;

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

            float targetHalfHeight = aspect >= targetAspect
                ? arenaH * 0.5f
                : (arenaW * 0.5f) / aspect;

            if (_smoothedHalfHeight <= 0f || !Application.isPlaying)
                _smoothedHalfHeight = targetHalfHeight;
            else
                _smoothedHalfHeight += (targetHalfHeight - _smoothedHalfHeight) * (1f - MathF.Exp(-5.0f * Time.unscaledDeltaTime));

            float zoomScale = state.CameraRig != null ? MathF.Max(0.05f, state.CameraRig.ZoomScale) : 1f;
            _camera.orthographic = true;
            _camera.orthographicSize = _smoothedHalfHeight / zoomScale;

            Vec2 center = state.CameraCenter;
            transform.position = new Vector3(center.X + shakeOffset.X, center.Y + shakeOffset.Y, -10f);
        }

        public Vec2 ScreenToArenaWorld(Vector2 screenPosition)
        {
            if (_camera == null) _camera = GetComponent<Camera>();
            Rect pr = _camera.pixelRect;
            float cx = Mathf.Clamp(screenPosition.x, pr.xMin, pr.xMax);
            float cy = Mathf.Clamp(screenPosition.y, pr.yMin, pr.yMax);
            Vector3 world = _camera.ScreenToWorldPoint(new Vector3(cx, cy, -_camera.transform.position.z));
            return new Vec2(world.x, world.y);
        }
    }
}
