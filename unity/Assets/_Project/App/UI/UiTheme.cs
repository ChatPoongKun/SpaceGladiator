using System;
using System.Collections.Generic;
using SpaceGladiator.Data;
using SpaceGladiator.Presentation;
using SpaceGladiator.Presentation.UI;
using UnityEngine;
using UnityEngine.EventSystems;
using UnityEngine.UI;

namespace SpaceGladiator.App.UI
{
    /// <summary>Lightweight pointer/scroll/drag hook attached to interactive procedural uGUI elements.</summary>
    public sealed class UiPointerHooks : MonoBehaviour,
        IPointerEnterHandler, IPointerExitHandler, IPointerClickHandler,
        IScrollHandler, IBeginDragHandler, IDragHandler, IEndDragHandler
    {
        public Action PointerEntered;
        public Action PointerExited;
        public Action<PointerEventData> PointerClicked;
        public Action<PointerEventData> Scrolled;
        public Action<PointerEventData> DragBegan;
        public Action<PointerEventData> Dragged;
        public Action<PointerEventData> DragEnded;

        public void OnPointerEnter(PointerEventData eventData) => PointerEntered?.Invoke();
        public void OnPointerExit(PointerEventData eventData) => PointerExited?.Invoke();
        public void OnPointerClick(PointerEventData eventData) => PointerClicked?.Invoke(eventData);
        public void OnScroll(PointerEventData eventData)
        {
            if (Scrolled != null)
            {
                Scrolled.Invoke(eventData);
            }
            else if (transform.parent != null)
            {
                ExecuteEvents.ExecuteHierarchy(transform.parent.gameObject, eventData, ExecuteEvents.scrollHandler);
            }
        }
        public void OnBeginDrag(PointerEventData eventData)
        {
            if (DragBegan != null)
            {
                DragBegan.Invoke(eventData);
            }
            else if (transform.parent != null)
            {
                ExecuteEvents.ExecuteHierarchy(transform.parent.gameObject, eventData, ExecuteEvents.beginDragHandler);
            }
        }
        public void OnDrag(PointerEventData eventData)
        {
            if (Dragged != null)
            {
                Dragged.Invoke(eventData);
            }
            else if (transform.parent != null)
            {
                ExecuteEvents.ExecuteHierarchy(transform.parent.gameObject, eventData, ExecuteEvents.dragHandler);
            }
        }
        public void OnEndDrag(PointerEventData eventData)
        {
            if (DragEnded != null)
            {
                DragEnded.Invoke(eventData);
            }
            else if (transform.parent != null)
            {
                ExecuteEvents.ExecuteHierarchy(transform.parent.gameObject, eventData, ExecuteEvents.endDragHandler);
            }
        }
    }

    /// <summary>
    /// Shared procedural uGUI factory & visual palette matching Space Gladiator's dark glass & ice-cyan theme.
    /// </summary>
    public static class UiTheme
    {
        public static readonly Color IceCyan = new Color(0.32f, 0.85f, 1.00f, 1f);
        public static readonly Color PanelBg = new Color(0.04f, 0.08f, 0.14f, 0.88f);
        public static readonly Color PlateDark = new Color(0.02f, 0.04f, 0.08f, 0.94f);
        public static readonly Color ButtonBg = new Color(0.09f, 0.18f, 0.28f, 0.94f);
        public static readonly Color WarnRed = new Color(1.00f, 0.30f, 0.30f, 1f);
        public static readonly Color GoldFever = new Color(1.00f, 0.78f, 0.24f, 1f);
        public static readonly Color EmeraldPos = new Color(0.32f, 0.94f, 0.65f, 1f);
        public static readonly Color TextPrimary = new Color(0.92f, 0.96f, 1.00f, 1f);
        public static readonly Color TextMuted = new Color(0.62f, 0.75f, 0.86f, 1f);

        private static Font _cachedFont;
        private static Font _cachedTitleLogoFont;

        public static Font DefaultFont
        {
            get
            {
                if (_cachedFont == null)
                {
                    _cachedFont = Resources.Load<Font>("Fonts/April16th-Promise")
                                  ?? Resources.Load<Font>("Fonts/DriftMenu")
                                  ?? Resources.Load<Font>("Fonts/MulmaruMono")
                                  ?? Resources.GetBuiltinResource<Font>("LegacyRuntime.ttf");
                }
                return _cachedFont;
            }
        }

        public static Font TitleLogoFont
        {
            get
            {
                if (_cachedTitleLogoFont == null)
                {
                    _cachedTitleLogoFont = Resources.Load<Font>("Fonts/DriftMenu") ?? DefaultFont;
                }
                return _cachedTitleLogoFont;
            }
        }

        public static RectTransform CreatePanel(Transform parent, string name, Color color, Vector2 anchorMin, Vector2 anchorMax, Vector2 offsetMin, Vector2 offsetMax, bool raycastTarget = true)
        {
            var go = new GameObject(name, typeof(RectTransform), typeof(CanvasRenderer), typeof(Image));
            go.transform.SetParent(parent, false);
            var rt = go.GetComponent<RectTransform>();
            rt.anchorMin = anchorMin;
            rt.anchorMax = anchorMax;
            rt.offsetMin = offsetMin;
            rt.offsetMax = offsetMax;
            var img = go.GetComponent<Image>();
            img.color = color;
            img.raycastTarget = raycastTarget && color.a > 0.001f;
            return rt;
        }

        public static UiPointerHooks AttachHooks(GameObject go)
        {
            if (go == null) return null;
            return go.GetComponent<UiPointerHooks>() ?? go.AddComponent<UiPointerHooks>();
        }

        public static float GetScrollTicks(PointerEventData eventData)
        {
            if (eventData == null) return 0f;
            float perTick = 6f;
            if (EventSystem.current != null &&
                EventSystem.current.currentInputModule is UnityEngine.InputSystem.UI.InputSystemUIInputModule inputModule &&
                inputModule.scrollDeltaPerTick > 0.001f)
            {
                perTick = inputModule.scrollDeltaPerTick;
            }
            return eventData.scrollDelta.y / perTick;
        }

        public static Text CreateText(Transform parent, string name, string content, int fontSize, Color color, TextAnchor alignment = TextAnchor.MiddleLeft,
            Vector2? anchorMin = null, Vector2? anchorMax = null, Vector2? offsetMin = null, Vector2? offsetMax = null)
        {
            var go = new GameObject(name, typeof(RectTransform), typeof(CanvasRenderer), typeof(Text));
            go.transform.SetParent(parent, false);
            var rt = go.GetComponent<RectTransform>();
            rt.anchorMin = anchorMin ?? Vector2.zero;
            rt.anchorMax = anchorMax ?? Vector2.one;
            rt.offsetMin = offsetMin ?? Vector2.zero;
            rt.offsetMax = offsetMax ?? Vector2.zero;
            var txt = go.GetComponent<Text>();
            txt.font = DefaultFont;
            txt.fontSize = fontSize;
            txt.color = color;
            txt.alignment = alignment;
            txt.text = content;
            txt.raycastTarget = false;
            return txt;
        }

        public static Button CreateButton(Transform parent, string name, string label, Color bgColor, Vector2 anchorMin, Vector2 anchorMax, Vector2 offsetMin, Vector2 offsetMax, int fontSize = 16)
        {
            var go = new GameObject(name, typeof(RectTransform), typeof(CanvasRenderer), typeof(Image), typeof(Button));
            go.transform.SetParent(parent, false);
            var rt = go.GetComponent<RectTransform>();
            rt.anchorMin = anchorMin;
            rt.anchorMax = anchorMax;
            rt.offsetMin = offsetMin;
            rt.offsetMax = offsetMax;
            var img = go.GetComponent<Image>();
            img.color = bgColor;
            var btn = go.GetComponent<Button>();
            ColorBlock cb = btn.colors;
            cb.normalColor = Color.white;
            cb.highlightedColor = new Color(1.18f, 1.25f, 1.35f, 1f);
            cb.pressedColor = new Color(0.75f, 0.85f, 0.95f, 1f);
            btn.colors = cb;

            CreateText(go.transform, "Label", label, fontSize, TextPrimary, TextAnchor.MiddleCenter);
            return btn;
        }

        public static (Image fill, Text label) CreateMeterBar(Transform parent, string name, Color fillColor, Vector2 anchorMin, Vector2 anchorMax, Vector2 offsetMin, Vector2 offsetMax)
        {
            var bg = CreatePanel(parent, name, new Color(0.05f, 0.08f, 0.12f, 0.85f), anchorMin, anchorMax, offsetMin, offsetMax);
            var fillRt = CreatePanel(bg, "Fill", fillColor, Vector2.zero, Vector2.one, new Vector2(2f, 2f), new Vector2(-2f, -2f));
            fillRt.pivot = new Vector2(0f, 0.5f);
            var fillImg = fillRt.GetComponent<Image>();
            var txt = CreateText(bg, "Value", string.Empty, 12, TextPrimary, TextAnchor.MiddleCenter);
            return (fillImg, txt);
        }

        public static Slider CreateSlider(Transform parent, string name, Vector2 anchorMin, Vector2 anchorMax, Vector2 offsetMin, Vector2 offsetMax)
        {
            var root = CreatePanel(parent, name, new Color(0.07f, 0.12f, 0.18f, 0.95f), anchorMin, anchorMax, offsetMin, offsetMax, raycastTarget: true);
            var fillArea = CreatePanel(root, "FillArea", Color.clear, new Vector2(0f, 0.25f), new Vector2(1f, 0.75f), new Vector2(8f, 0f), new Vector2(-8f, 0f), raycastTarget: false);
            var fill = CreatePanel(fillArea, "Fill", IceCyan, Vector2.zero, Vector2.one, Vector2.zero, Vector2.zero, raycastTarget: false);
            var handleArea = CreatePanel(root, "HandleArea", Color.clear, Vector2.zero, Vector2.one, new Vector2(8f, 0f), new Vector2(-8f, 0f), raycastTarget: false);
            var handle = CreatePanel(handleArea, "Handle", Color.white, Vector2.zero, new Vector2(0f, 1f), new Vector2(-8f, -2f), new Vector2(8f, 2f), raycastTarget: true);

            var slider = root.gameObject.AddComponent<Slider>();
            slider.fillRect = fill;
            slider.handleRect = handle;
            slider.targetGraphic = handle.GetComponent<Image>();
            slider.minValue = 0f;
            slider.maxValue = 1f;
            return slider;
        }

        public static Sprite LoadModuleSprite(string moduleId)
        {
            if (string.IsNullOrEmpty(moduleId)) return null;
            Sprite s = Resources.Load<Sprite>($"Items/modules/{moduleId}");
            if (s != null) return s;
            Sprite[] all = Resources.LoadAll<Sprite>($"Items/modules/{moduleId}");
            return all != null && all.Length > 0 ? all[0] : null;
        }

        private static readonly Dictionary<string, Texture2D> TextureCache = new Dictionary<string, Texture2D>(StringComparer.OrdinalIgnoreCase);

        public static Texture2D LoadItemTexture(IDictionary<string, Newtonsoft.Json.Linq.JToken> extra, string folder, string id, string name)
        {
            if (extra != null && extra.TryGetValue("image", out var tok) && tok != null)
            {
                string raw = tok.ToString();
                if (!string.IsNullOrEmpty(raw))
                {
                    Texture2D tex = LoadResourceTex(NormalizeImagePath(raw));
                    if (tex != null) return tex;
                }
            }
            if (!string.IsNullOrEmpty(id))
            {
                Texture2D byId = LoadResourceTex($"Items/{folder}/{id}");
                if (byId != null) return byId;
                Texture2D byIdClean = LoadResourceTex($"Items/{folder}/{id.Replace('_', ' ')}");
                if (byIdClean != null) return byIdClean;
            }
            if (!string.IsNullOrEmpty(name))
            {
                Texture2D byName = LoadResourceTex($"Items/{folder}/{name.ToLowerInvariant()}");
                if (byName != null) return byName;
            }
            return null;
        }

        private static string NormalizeImagePath(string raw)
        {
            string s = raw.Replace('\\', '/');
            if (s.StartsWith("assets/", StringComparison.OrdinalIgnoreCase)) s = s.Substring("assets/".Length);
            if (s.StartsWith("items/", StringComparison.OrdinalIgnoreCase)) s = "Items/" + s.Substring("items/".Length);
            int dot = s.LastIndexOf('.');
            if (dot > 0) s = s.Substring(0, dot);
            return s;
        }

        private static Texture2D LoadResourceTex(string resourcePath)
        {
            if (string.IsNullOrEmpty(resourcePath)) return null;
            if (TextureCache.TryGetValue(resourcePath, out var cached)) return cached;
            Texture2D tex = Resources.Load<Texture2D>(resourcePath);
            TextureCache[resourcePath] = tex;
            return tex;
        }

        public static Material CreateFrostedMaterial(Vector2 paneSizePx, float chamferPx = 10f)
        {
            Shader s = Shader.Find("SpaceGladiator/FrostedGlass");
            if (s == null) return null;
            var mat = new Material(s);
            mat.SetVector("_PaneSize", new Vector4(Mathf.Max(64f, paneSizePx.x), Mathf.Max(64f, paneSizePx.y), 0f, 0f));
            mat.SetFloat("_ChamferPx", chamferPx);
            mat.SetFloat("_UseGlobalBg", 1f);
            mat.SetFloat("_HoverMix", 0f);
            return mat;
        }

        public static RectTransform CreateFrostedPanel(Transform parent, string name, Color tint, Vector2 paneSizePx,
            Vector2 anchorMin, Vector2 anchorMax, Vector2 offsetMin, Vector2 offsetMax, float chamferPx = 10f)
        {
            var rt = CreatePanel(parent, name, tint, anchorMin, anchorMax, offsetMin, offsetMax);
            var img = rt.GetComponent<Image>();
            img.material = CreateFrostedMaterial(paneSizePx, chamferPx);
            return rt;
        }

        public static VectorCanvasGraphic CreateVectorLayer(Transform parent, string name, bool additive)
        {
            var go = new GameObject(name, typeof(RectTransform), typeof(CanvasRenderer), typeof(VectorCanvasGraphic));
            go.transform.SetParent(parent, false);
            var rt = go.GetComponent<RectTransform>();
            rt.anchorMin = Vector2.zero;
            rt.anchorMax = Vector2.one;
            rt.offsetMin = Vector2.zero;
            rt.offsetMax = Vector2.zero;
            var vg = go.GetComponent<VectorCanvasGraphic>();
            vg.SetAdditive(additive);
            return vg;
        }

        public static void SetLayerRecursive(GameObject go, int layer)
        {
            if (go == null) return;
            go.layer = layer;
            Transform t = go.transform;
            for (int i = 0; i < t.childCount; i++)
            {
                SetLayerRecursive(t.GetChild(i).gameObject, layer);
            }
        }

        public static Color ResolveRarityColor(string rarity)
        {
            switch ((rarity ?? "NORMAL").ToUpperInvariant())
            {
                case "UNCOMMON": return new Color(0.45f, 0.90f, 0.56f, 1f);
                case "RARE": return new Color(0.42f, 0.78f, 1.00f, 1f);
                case "EPIC": return new Color(0.76f, 0.48f, 1.00f, 1f);
                case "LEGENDARY": return new Color(1.00f, 0.74f, 0.28f, 1f);
                default: return new Color(0.76f, 0.84f, 0.92f, 1f);
            }
        }

        public static void ApplyLocaleFont(LocalizationService loc, params Text[] texts)
        {
            Font f = loc?.LoadActiveUnityFont() ?? DefaultFont;
            if (f == null || texts == null) return;
            for (int i = 0; i < texts.Length; i++)
            {
                if (texts[i] != null) texts[i].font = f;
            }
        }

        public static void DestroySafe(UnityEngine.Object obj)
        {
            if (obj == null) return;
            if (Application.isPlaying) UnityEngine.Object.Destroy(obj);
            else UnityEngine.Object.DestroyImmediate(obj);
        }
    }
}
