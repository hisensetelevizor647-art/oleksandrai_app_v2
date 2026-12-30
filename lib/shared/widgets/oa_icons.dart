import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Exact web SVG icon library for OleksandrAi (ported verbatim from `icons-catalog.md`).
/// All icons use standard lowercase SVG attributes for `flutter_svg` and tint cleanly
/// via [ColorFilter.mode].
class OaIcons {
  const OaIcons._();

  /// Exact `MobileMenuIcon` (`Header.jsx:33`).
  static const String menu =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 -960 960 960" fill="currentColor"><path d="M209.62-560q-12.75,0-21.37-8.62T179.62-590q0-12.38 8.62-21.19T209.62-620H750q12.38,0 21.19,8.81T780-589.81t-8.81,21.19T750-560H209.62Zm0,220q-12.75,0-21.37-8.63t-8.62-21.38t8.62-21.37T209.62-400H750q12.38,0 21.19,8.63T780-369.99t-8.81,21.37T750-340H209.62Z"/></svg>';

  /// Exact `EditRectangleIcon` / `NewChatSvgIcon` (`Header.jsx:40`, `Sidebar.jsx:223`).
  static const String newChat =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 -960 960 960" fill="currentColor"><path d="M426-152q-19.16,0-37.54-0.31t-32.23-1.31q-17.62,0-32.46-0.62Q247.54-160.46 204-204T154.23-323.89q-0.62-14.85-0.62-32.46q-1-13.85-1.31-32.23T152-426.12V-534q0-19.18 0.31-37.59t1.31-33.13q0-16.66 0.62-31.51Q160.46-712.46 204-756t119.77-49.77q14.85-0.62 32.46-1.62q13.85,0 32.23-0.31T426-808h46.19q14,0 21,8.8t7,19.2t-7.17,19.2T472.06-752H425.79q-18.02,0-35.69,0.31t-30.9,0.31q-16.62,1-30.85,1.62q-52.59,4.05-83.33,34.79t-34.79,83.33q-0.62,15.74-0.62,32.85q-1,14.23-1.31,31.45T208-534v107.88q0,16.12 0.31,33.32t1.31,31.38q0,17.44 0.62,32.96q4,52.54 34.75,83.35t83.37,34.88q14.23,0.62 30.85,0.62q13.23,1 30.9,1.31T426-208H534q18.23,0 35.9-0.31t30.9-1.31q16.62,0 30.85-0.62q52.62-4.06 83.37-34.88t34.75-83.35q1-15.56 1.62-33.05q0-14.03 0.31-31.24T752-426.12v-41q0-14 8.8-21t19.2-7t19.2,7t8.8,21v41q0,19.16-0.31,37.54t-0.31,32.23q-1,17.62-1.62,32.46Q799.54-247.54 756-204T636.23-154.23q-14.85,0.62-31.51,0.62q-14.73,1-33.13,1.31T534-152H426Zm-4.35-240q-11.92,0-19.96-8.03t-8.04-19.36V-434.4q0-53.98 20.08-102.5t57.5-86.44L696.67-850.58q15.19-15.98 35.05-23.77t40.53-7.8q21.26,0 40.97,8.23T849-850q15.58,15.96 23.37,35.91t7.79,40.59q0,21.55-7.76,41.36T849.1-697.18L624.11-470.73q-37.92,38.31-86.41,58.52T435.27-392H421.65Zm28.11-56q38.17-2.85 72.65-18.85T583.96-510L809.62-735.77q7.38-7.85 10.96-17.61t3.58-20.02q0-9.88-3.58-19.53t-10.96-17.42q-8.15-7.77-17.62-11.79t-19.62-4.02q-9.77,0-19.12,4.02t-17.12,11.79L511-584.58q-27.15,27.15-42.9,62.46T449.77-448Z"/></svg>';

  /// Sleek pencil-on-line (ONLY for Rename Chat).
  static const String rename =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"><path d="M4 20h16"/><path d="m14.8 4.6 3.6 3.6L9.2 17.4H5.6v-3.6z"/><path d="m12.8 6.6 3.6 3.6"/></svg>';

  /// Sleek edit-bubble / pen-nib (ONLY for Edit Message).
  static const String editMessage =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"><path d="M21 11.5a8.5 8.5 0 0 1-12.5 7.5L4 20l1-4.3A8.5 8.5 0 1 1 21 11.5Z"/><path d="m10 13.5 4.2-4.2 1.6 1.6-4.2 4.2H10z"/></svg>';

  /// Sound-wave with interrupt bolt (for Voice Mode barge-in toggle).
  static const String bargeIn =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><path d="M4 10v4"/><path d="M8 7v10"/><path d="M12 4v6"/><path d="M20 10v4"/><path d="m15.2 11-2.2 4h2.5l-1.5 4.5 3.8-5.5h-2.6z" fill="currentColor" stroke="none"/></svg>';

  /// Interactive window / blocks (for MCP Apps in Work).
  static const String mcpApp =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="4" width="18" height="16" rx="2.8"/><path d="M3 9h18"/><circle cx="6.5" cy="6.5" r="0.7" fill="currentColor" stroke="none"/><circle cx="9.2" cy="6.5" r="0.7" fill="currentColor" stroke="none"/><rect x="6.5" y="12" width="4.5" height="4.5" rx="1"/><path d="M13.5 13h4"/><path d="M13.5 16h3"/></svg>';

  /// Exact `TempChatShieldIcon` (`Header.jsx:47`).
  static const String tempChat =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M10.1 2.182a10 10 0 0 1 3.8 0"/><path d="M13.9 21.818a10 10 0 0 1-3.8 0"/><path d="M17.609 3.72a10 10 0 0 1 2.69 2.7"/><path d="M2.182 13.9a10 10 0 0 1 0-3.8"/><path d="M20.28 17.61a10 10 0 0 1-2.7 2.69"/><path d="M21.818 10.1a10 10 0 0 1 0 3.8"/><path d="M3.721 6.391a10 10 0 0 1 2.7-2.69"/><path d="m6.163 21.117-2.906.85a1 1 0 0 1-1.236-1.169l.965-2.98"/></svg>';

  /// Exact Back-to-Chat icon (`Header.jsx:167`).
  static const String backToChat =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><path d="M7.75 19.36A8.5 8.5 0 1 0 4.64 16.25L3.6 19.6a.65.65 0 0 0 .8.8l3.35-1.04Z"/><path d="M10.2 9.2 7.5 12l2.7 2.8"/><path d="M7.5 12h6.3a2.2 2.2 0 0 1 2.2 2.2v1.3"/></svg>';

  /// Exact `WorkChatTabSvg` (`WorkIcons.jsx`).
  static const String chatBubble =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none"><path d="M4.2 11.5C4.2 7.36 7.69 4 12 4C16.31 4 19.8 7.36 19.8 11.5C19.8 15.64 16.31 19 12 19C10.58 19 9.25 18.63 8.11 17.99L4.5 19.2L5.59 15.72C4.71 14.52 4.2 13.07 4.2 11.5Z" stroke="currentColor" stroke-width="1.8" stroke-linejoin="round"/><circle cx="9.2" cy="11.5" r="1.05" fill="currentColor"/><circle cx="12" cy="11.5" r="1.05" fill="currentColor"/><circle cx="14.8" cy="11.5" r="1.05" fill="currentColor"/></svg>';

  /// Exact Widgets 4-geometric-shapes icon (`Header.jsx:242`).
  static const String widgets =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 20 20" fill="currentColor"><path fill-rule="evenodd" clip-rule="evenodd" d="M6.35352 3.1464L9.35352 6.14642C9.43935 6.25103 9.5 6.36003 9.5 6.50091C9.4998 6.6332 9.44704 6.75988 9.35352 6.85346L6.35352 9.85347C6.14584 10.0609 5.85611 10.0243 5.64648 9.85347L2.64648 6.85346C2.55296 6.75988 2.5002 6.6332 2.5 6.50091C2.5 6.36841 2.55285 6.24017 2.64648 6.14642L5.64648 3.1464C5.8552 2.97421 6.14635 2.93936 6.35352 3.1464ZM6 8.79194L3.70703 6.49994L6 4.20696L8.29297 6.49994L6 8.79194Z"/><path d="M16.8984 3.7509C16.9875 3.90632 16.986 4.09826 16.8955 4.25286L15.5791 6.49994L16.8955 8.74702C16.986 8.90159 16.9874 9.09354 16.8984 9.24898C16.8093 9.40436 16.643 9.49996 16.4638 9.49996H11.5C11.3198 9.49996 11.1532 9.4028 11.0644 9.24605C10.976 9.08949 10.9789 8.89736 11.0713 8.74312L12.417 6.49994L11.0713 4.25676C10.9789 4.1025 10.976 3.91037 11.0644 3.75383C11.1532 3.59717 11.3199 3.49992 11.5 3.49992H16.4638C16.6429 3.51309 16.8055 3.58909 16.8984 3.7509ZM13.4287 6.2431C13.5152 6.4107 13.5166 6.58638 13.4287 6.75678L12.3828 8.49995H15.5918L14.5683 6.75287C14.477 6.59683 14.477 6.40303 14.5683 6.24701L15.5918 4.49993H12.3828L13.4287 6.2431Z"/><path fill-rule="evenodd" clip-rule="evenodd" d="M7.25293 10.9668C7.40708 10.8793 7.59647 10.8801 7.75 10.9687C7.90356 11.0574 7.99869 11.2211 8 11.3984L8.01074 12.8388L9.30762 13.6054C9.42811 13.6994 9.49994 13.8448 9.5 14C9.5 14.1773 9.40587 14.3418 9.25293 14.4316L8.01074 15.1601L7.99512 16.667C7.97406 16.8184 7.88446 16.9536 7.75 17.0312C7.59642 17.1199 7.40713 17.1207 7.25293 17.0332L6 16.3203L4.74707 17.0332C4.59287 17.1207 4.40358 17.1199 4.25 17.0312C4.09643 16.9425 4.00124 16.7789 4 16.6015L3.99023 15.1601L2.74707 14.4316C2.59413 14.3418 2.5 14.1773 2.5 14C2.50006 13.8448 2.57188 13.6994 2.69238 13.6054L3.99023 12.8388L4 11.3984C4.00131 11.2211 4.09644 11.0574 4.25 10.9687C4.40353 10.8793 4.59292 10.8793 4.74707 10.9668L6 11.6787L7.25293 10.9668ZM4.99512 12.2568L5.75293 12.6884C5.90608 12.7754 6.09392 12.7754 6.24707 12.6884L7.00586 12.2568L7.01172 13.1308C7.01308 13.3068 7.10706 13.4695 7.25879 13.5586L8.01172 14L7.25879 14.4414C7.10706 14.5304 7.01315 14.6932 7.01172 14.8691L7.00586 15.7422L6.24707 15.3115C6.09397 15.2246 5.90603 15.2246 5.75293 15.3115L4.99512 15.7422L4.98828 14.8691C4.98703 14.7152 4.91459 14.5716 4.79492 14.4785L3.98926 14L4.74121 13.5586C4.87421 13.4805 4.96267 13.3457 4.9834 13.1953L4.99512 12.2568Z"/><path fill-rule="evenodd" clip-rule="evenodd" d="M14 11C15.6568 11 16.9999 12.3432 17 14C17 15.6568 15.6569 17 14 17C12.3431 17 11 15.6568 11 14C11.0001 12.3432 12.3432 11 14 11ZM12 14C12.0001 12.8955 12.8955 12 14 12C15.1045 12 15.9999 12.8955 16 14C16 15.1045 15.1046 16 14 16C12.8954 16 12 15.1045 12 14Z"/></svg>';

  /// Lucide `Plus` (`PromptBar.jsx`).
  static const String plus =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M5 12h14"/><path d="M12 5v14"/></svg>';

  /// Exact `BuiltinCameraIcon` (`LeftMenuDropdown.jsx:114`).
  static const String camera =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none"><path opacity=".5" d="M2 12C2 7.28595 2 4.92893 3.46447 3.46447 4.92893 2 7.28595 2 12 2c4.714 0 7.0711 0 8.5355 1.46447C22 4.92893 22 7.28595 22 12c0 4.714 0 7.0711-1.4645 8.5355C19.0711 22 16.714 22 12 22c-4.71405 0-7.07107 0-8.53553-1.4645C2 19.0711 2 16.714 2 12z" stroke="currentColor" stroke-width="1.5"/><circle cx="12" cy="12" r="4" stroke="currentColor" stroke-width="1.5"/></svg>';

  /// Exact `AddFromGalleryIcon` (`LeftMenuDropdown.jsx:121`).
  static const String gallery =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none"><path d="M22 12c0 4.714 0 7.0711-1.4645 8.5355C19.0711 22 16.714 22 12 22c-4.71405 0-7.07107 0-8.53553-1.4645C2 19.0711 2 16.714 2 12" stroke="currentColor" stroke-width="1.5" stroke-linecap="round"/><path opacity=".5" d="M2 12.5001l1.75159-1.5326C4.66286 10.1702 6.03628 10.2159 6.89249 11.0721l4.28971 4.2897C11.8694 16.0491 12.9512 16.1428 13.7464 15.5839L14.0446 15.3744C15.1888 14.5702 16.7369 14.6634 17.7765 15.599L21 18.5001" stroke="currentColor" stroke-width="1.5" stroke-linecap="round"/><path d="M15 5.5h3.5m0 0H22m-3.5 0V9m0-3.5V2" stroke="currentColor" stroke-width="1.5" stroke-linecap="round"/></svg>';

  /// Exact `AddFilesIcon` (`LeftMenuDropdown.jsx:129`).
  static const String files =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="144 144 512 512" fill="currentColor"><g><path d="m229.9 578.12h149.92c4.4336 0 8.0195-3.5859 8.0195-8.0195s-3.5859-8.0195-8.0195-8.0195l-149.92-.003906c-22.371 0-40.582-18.203-40.582-40.582v-291.59c0-22.379 18.207-40.586 40.582-40.586h243c22.375 0 40.578 18.203 40.578 40.586v137.78c0 4.4219 3.5859 8.0156 8.0195 8.0156s8.0195-3.5938 8.0195-8.0156l.003906-137.78c-.007812-31.215-25.402-56.617-56.621-56.617h-243c-31.215 0-56.617 25.402-56.617 56.617v291.59c0 31.227 25.402 56.625 56.617 56.625z"/><path d="m509.34 391.98c-64.711 0-117.36 52.652-117.36 117.36 0 64.719 52.656 117.37 117.36 117.37 64.719 0 117.37-52.652 117.37-117.37 0-64.707-52.652-117.36-117.36-117.36zm0 218.7c-55.871 0-101.32-45.457-101.32-101.33 0-55.879 45.449-101.32 101.32-101.32 55.879 0 101.33 45.449 101.33 101.32s-45.453 101.33-101.33 101.33z"/><path d="m557.94 501.32h-40.57v-40.578c0-4.4297-3.6016-8.0195-8.0312-8.0195-4.4297 0-8.0195 3.5938-8.0195 8.0195v40.578h-40.578c-4.4297 0-8.0195 3.5938-8.0195 8.0195 0 4.4297 3.5938 8.0312 8.0195 8.0312h40.578v40.57c0 4.4297 3.5938 8.0273 8.0195 8.0273 4.4297 0 8.0312-3.5977 8.0312-8.0273v-40.57h40.57c4.4297 0 8.0273-3.6016 8.0273-8.0312 0-4.4297-3.5977-8.0195-8.0195-8.0195z"/><path d="m440.58 270.48H262.22c-4.4336 0-8.0195 3.5859-8.0195 8.0195 0 4.4219 3.5859 8.0156 8.0195 8.0156h178.36c4.4336 0 8.0195-3.5938 8.0195-8.0156 0-4.4336-3.582-8.0195-8.0156-8.0195z"/><path d="m448.6 363.55c0-4.4336-3.5859-8.0273-8.0195-8.0273h-178.36c-4.4336 0-8.0195 3.5938-8.0195 8.0273 0 4.4219 3.5859 8.0156 8.0195 8.0156h178.36c4.4375-.007812 8.0195-3.5938 8.0195-8.0156z"/><path d="m262.22 440.58c-4.4336 0-8.0195 3.5859-8.0195 8.0195s3.5859 8.0195 8.0195 8.0195h105.46c4.4336 0 8.0195-3.5859 8.0195-8.0195s-3.5859-8.0195-8.0195-8.0195z"/></g></svg>';

  /// Exact `AddLinkIcon` (`LeftMenuDropdown.jsx:142`).
  static const String link =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none"><path d="M8.99991 11.9999H14.9999" stroke="currentColor" stroke-width="1.5" stroke-linecap="round"/><path opacity=".5" d="M9 18H8c-3.31371 0-6-2.6863-6-6C2 8.68629 4.68629 6 8 6H9" stroke="currentColor" stroke-width="1.5" stroke-linecap="round"/><path opacity=".5" d="M15 6h1c3.3137 0 6 2.68629 6 6 0 3.3137-2.6863 6-6 6H15" stroke="currentColor" stroke-width="1.5" stroke-linecap="round"/></svg>';

  /// Exact `McpConnectorsIcon` (`LeftMenuDropdown.jsx:150`).
  static const String connectors =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="144 144 512 512" fill="currentColor"><path d="m565.31 217.92c-45.402-40.633-104.17-63.125-165.1-63.191-60.926-.066406-119.74 22.305-165.23 62.836-45.484 40.535-74.453 96.398-81.379 156.93-6.6641 60.016 8.707 120.41 43.25 169.93 34.543 49.523 85.906 84.812 144.53 99.289 16.879 4.1016 34.703.17969 48.305-10.625 13.969-10.953 22.102-27.734 22.039-45.484v-67.242h19.492c4.293-.019531 8.4531-1.4922 11.801-4.1836 3.3516-2.6875 5.6875-6.4297 6.6367-10.617 3.4922-14.027 12.969-25.812 25.914-32.242l2.7852-1.418c3.1484-1.5508 5.8008-3.957 7.6484-6.9414 1.8477-2.9844 2.8203-6.4258 2.8086-9.9375v-64.062c-.046875-4.3516-1.6094-8.5547-4.4258-11.875s-6.7031-5.5508-10.988-6.3086v-72.062c-.007813-5.5859-2.2344-10.945-6.1836-14.895-3.9531-3.9531-9.3086-6.1758-14.898-6.1836h-104.7c-5.5859.007812-10.945 2.2305-14.898 6.1836-3.9492 3.9492-6.1719 9.3086-6.1836 14.895v72.062c-4.2852.75781-8.1719 2.9883-10.988 6.3086-2.8164 3.3203-4.3789 7.5234-4.4219 11.875v64.141c-.015625 3.5117.95703 6.9531 2.8047 9.9375 1.8516 2.9844 4.5 5.3906 7.6484 6.9414l2.8008 1.418c13.047 6.5508 22.551 18.508 25.98 32.699 1.0117 4.0898 3.3672 7.7227 6.6836 10.324 3.3203 2.5977 7.4102 4.0117 11.625 4.0195h19.523v67.211c.015625 10.516-4.8242 20.453-13.117 26.922-7.8828 6.3594-18.273 8.6875-28.117 6.2969-51.277-12.375-96.559-42.422-127.89-84.859-31.332-42.441-46.711-94.559-43.434-147.21 3.2734-52.648 24.992-102.46 61.344-140.69 36.348-38.227 85-62.43 137.42-68.355 54.883-6.3203 110.17 7.8398 155.26 39.762 45.09 31.926 76.812 79.367 89.078 133.23 12.27 53.871 4.2227 110.37-22.594 158.67s-70.52 85.004-122.73 103.07c-2.9727 1.0156-5.418 3.1758-6.793 6-1.375 2.8203-1.5703 6.0781-.53906 9.043 1.0273 2.9688 3.1992 5.4023 6.0273 6.7656 2.832 1.3633 6.0859 1.543 9.0508.5 54.637-18.906 100.95-56.32 130.9-105.77 29.961-49.449 41.688-107.82 33.148-165-8.5391-57.184-36.801-109.58-79.898-148.12zm-115.56 85.332v68.832l-99.566.003907v-68.836zm-114.84 148.94-.20312-56.488h130.46l-.003907 56.41-.20312.09375-.003907.003906c-18.07 9.0391-31.586 25.164-37.328 44.539h-55.309c-5.7344-19.387-19.262-35.52-37.344-44.555z"/></svg>';

  /// Exact `GlobeSearchIcon` (`LeftMenuDropdown.jsx:165`, `PromptBar.jsx:52`).
  static const String fastResearch =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none"><path d="M21.79 20.76 21.07 20.04C21.44 19.48 21.66 18.8 21.66 18.08c0-1.98-1.6-3.58-3.58-3.58-1.98 0-3.58 1.6-3.58 3.58 0 1.98 1.6 3.58 3.58 3.58.73 0 1.4-.22 1.96-.59L20.76 21.79C20.9 21.93 21.09 22 21.27 22 21.46 22 21.64 21.93 21.78 21.79 22.07 21.5 22.07 21.04 21.79 20.76z" fill="currentColor"/><path opacity=".4" d="M2.02977 14.6299C2.02977 14.6599 2.00977 14.6999 2.00977 14.7299c.92 1.84 2.42001 3.35 4.26001 4.26C6.29978 18.9899 6.33977 18.9699 6.36977 18.9699c-.34-1.16-.6-2.35-.79-3.54C4.37977 15.2299 3.18977 14.9699 2.02977 14.6299z" fill="currentColor"/><path opacity=".4" d="M19.0701 6.42993C18.1301 4.45993 16.5401 2.86994 14.5801 1.93994 14.9401 3.12994 15.2401 4.34995 15.4401 5.56995 16.6601 5.76995 17.8801 6.05993 19.0701 6.42993z" fill="currentColor"/><path opacity=".4" d="M1.92969 6.43002C3.12969 6.07002 4.3497 5.77004 5.5697 5.57004c.2-1.19.45-2.37.79-3.53C6.3297 2.04004 6.28969 2.02002 6.25969 2.02002c-1.88.93-3.41 2.5-4.33 4.41z" fill="currentColor"/><path opacity=".4" d="M13.8197 5.36023C13.5797 4.06023 13.2797 2.76024 12.8497 1.50024 12.8297 1.43024 12.8297 1.37025 12.8197 1.29025 12.0797 1.11025 11.2997.990234 10.4997.990234c-.81001 0-1.58001.110016-2.33001.300016C8.15969 1.36025 8.16969 1.42024 8.14969 1.50024c-.42 1.26-.73 2.55999-.97 3.85999C9.38969 5.12023 11.6097 5.12023 13.8197 5.36023z" fill="currentColor"/><path opacity=".4" d="M5.36023 7.18018c-1.31.24-2.6.54-3.86.97C1.43023 8.17018 1.37022 8.17018 1.29022 8.18018c-.18.74-.299986 1.52-.299986 2.32002 0 .81.109986 1.58.299986 2.33C1.36022 12.8402 1.42023 12.8302 1.50023 12.8502 2.76023 13.2702 4.05023 13.5802 5.36023 13.8202 5.12023 11.6102 5.12023 9.39018 5.36023 7.18018z" fill="currentColor"/><path opacity=".4" d="M19.7009 8.18018C19.6309 8.18018 19.5709 8.17018 19.4909 8.15018 18.2309 7.73018 16.9309 7.42018 15.6309 7.18018c.25 2.21.25 4.43002 0 6.63002C16.9309 13.5702 18.2309 13.2702 19.4909 12.8402 19.5609 12.8202 19.6209 12.8302 19.7009 12.8202 19.8809 12.0702 20.0009 11.3002 20.0009 10.4902 20.0009 9.70017 19.8909 8.93018 19.7009 8.18018z" fill="currentColor"/><path opacity=".4" d="M7.17969 15.6401c.24 1.31.54 2.6.97 3.86C8.16969 19.5701 8.15969 19.6301 8.16969 19.7101 8.91969 19.8901 9.68969 20.0101 10.4997 20.0101 11.2997 20.0101 12.0797 19.9001 12.8197 19.7101 12.8297 19.6401 12.8297 19.5801 12.8497 19.5001c.42-1.26.73-2.55.97-3.86C12.7197 15.7601 11.6097 15.8501 10.4997 15.8501 9.38969 15.8401 8.27969 15.7601 7.17969 15.6401z" fill="currentColor"/><path opacity=".4" d="M6.94961 6.9501c-.3 2.36-.3 4.74 0 7.11C9.30961 14.3601 11.6896 14.3601 14.0596 14.0601 14.3596 11.7001 14.3596 9.3201 14.0596 6.9501c-2.37-.3-4.74999-.3-7.10999 0z" fill="currentColor"/></svg>';

  /// Exact `DeepResearchIcon` (`LeftMenuDropdown.jsx:179`).
  static const String deepResearch =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round"><circle cx="11" cy="11" r="8"/><path d="m21 21-4.3-4.3"/><path d="M11 8v6"/><path d="M8 11h6"/></svg>';

  /// Exact `PhotoStudioIcon` (`PromptBar.jsx:43`, `LeftMenuDropdown.jsx:156`).
  static const String photoStudio =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="144 144 512 512" fill="currentColor"><g fill-rule="evenodd"><path d="m258.3 316.03c0-31.883 25.848-57.73 57.73-57.73s57.727 25.848 57.727 57.73-25.844 57.727-57.727 57.727-57.73-25.844-57.73-57.727zm57.73-26.242c-14.492 0-26.242 11.75-26.242 26.242s11.75 26.238 26.242 26.238 26.238-11.746 26.238-26.238-11.746-26.242-26.238-26.242z"/><path d="m325.38 174.33h149.25c28.707 0 51.848 0 70.047 2.4492 18.895 2.5391 34.801 7.9727 47.441 20.609 12.633 12.637 18.066 28.543 20.609 47.441 2.4453 18.199 2.4453 41.336 2.4453 70.047v170.24c0 3.0078 0 5.957-.003907 8.8438v10.246c0 19.684 0 35.555-1.1992 48.34-1.2383 13.184-3.8555 24.676-10.109 35.043-3.0977 5.1445-6.7695 9.8945-10.918 14.172-.27344.28125-.54688.5625-.82422.84375-.27734.26953-.55469.54297-.83203.8125-4.2812 4.1562-9.0391 7.8281-14.184 10.934-10.367 6.25-21.863 8.8711-35.047 10.105-12.781 1.2031-28.656 1.2031-48.336 1.2031h-16.328-2.7617-149.25-2.7656-42.555c-15.266.003907-25.676.007813-34.664-2.125-14.449-3.4258-27.32-10.77-37.445-20.871-.019531-.023438-.039062-.042969-.058593-.058594-.019531-.023437-.039063-.042969-.058594-.0625-10.102-10.121-17.449-22.992-20.875-37.445-2.1328-8.9883-2.1289-19.398-2.125-34.664v-28.77c0-.34375.007813-.68359.019531-1.0234-.019531-4.9844-.019531-10.156-.019531-15.523v-170.24c0-28.707 0-51.848 2.4492-70.047 2.5391-18.898 7.9727-34.805 20.609-47.441s28.543-18.07 47.441-20.609c18.199-2.4492 41.34-2.4492 70.047-2.4492zm-95.289 405.94c-5.7734-5.8047-9.5391-13.961-11.602-29.301-1.6953-12.605-2.0625-28.465-2.1445-49.574.054687-.33594.21484-.65234.46094-.89453l3.2188-3.2188c34.504-34.504 90.996-32.625 123.13 4.0977 8.5234 9.7422 24.066 8.3516 30.723-2.7461l18.621-31.039c41.676-69.453 142.2-69.863 184.43-.74609 4.418 7.2266 6.7539 15.531 6.7539 24v1.4688c-.023437 25.73-.23047 44.305-2.1602 58.652-2.0195 15.004-5.668 23.133-11.223 28.914-.29688.30078-.59375.59766-.89844.89453-5.7812 5.5625-13.906 9.2109-28.918 11.23-15.586 2.0938-36.152 2.1602-65.461 2.1641h-1.543-146.95-1.5469c-29.305-.003906-49.875-.070312-65.457-2.1641-15.406-2.0742-23.562-5.8594-29.371-11.672-.023438-.023438-.046875-.042969-.066406-.066406zm353.59-155.62c-61.613-62.371-170.15-53.312-218.19 26.746l-10.5 17.5c-39.145-33.598-95.977-36.949-138.68-8.9883v-143.88c0-30.133.035156-51.148 2.168-67.004 2.0703-15.406 5.8594-23.562 11.668-29.371s13.965-9.5977 29.371-11.668c15.855-2.1328 36.871-2.168 67.004-2.168h146.95c30.129 0 51.145.035157 67.004 2.168 15.402 2.0703 23.559 5.8594 29.367 11.668 5.8125 5.8086 9.5977 13.965 11.672 29.371 2.1289 15.855 2.1641 36.871 2.1641 67.004z"/></g></svg>';

  /// Exact `WorkCodeSvg` (`WorkIcons.jsx`) / `CodeGenIcon` (`LeftMenuDropdown.jsx:188`).
  static const String codeEditor =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none"><path d="M8.5 8L4.2 12L8.5 16" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"/><path d="M15.5 8L19.8 12L15.5 16" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"/><path d="M13.6 6.2L10.4 17.8" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" opacity="0.7"/></svg>';

  /// Exact `WorkBrandSvg` (`WorkIcons.jsx`).
  static const String work =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none"><rect x="3.2" y="6.8" width="17.6" height="13.2" rx="3.4" stroke="currentColor" stroke-width="1.8"/><path d="M8.6 6.8V5.2C8.6 4.1 9.5 3.2 10.6 3.2H13.4C14.5 3.2 15.4 4.1 15.4 5.2V6.8" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/><path d="M3.4 11.8H20.6" stroke="currentColor" stroke-width="1.5" opacity="0.45"/><rect x="10.4" y="10.4" width="3.2" height="2.8" rx="0.9" fill="currentColor"/></svg>';

  /// Lucide `ClipboardCheck` (`LeftMenuDropdown.jsx` / `PromptBar.jsx` Tests).
  static const String tests =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><rect width="8" height="4" x="8" y="2" rx="1" ry="1"/><path d="M16 4h2a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2h2"/><path d="m9 14 2 2 4-4"/></svg>';

  /// Lucide `BookOpen` (`SettingsDrawer.jsx` / Learn Mode).
  static const String learnMode =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M12 7v14"/><path d="M3 18a1 1 0 0 1-1-1V4a1 1 0 0 1 1-1h5a4 4 0 0 1 4 4 4 4 0 0 1 4-4h5a1 1 0 0 1 1 1v13a1 1 0 0 1-1 1h-6a3 3 0 0 0-3 3 3 3 0 0 0-3-3z"/></svg>';

  /// Exact Translator icon (`Sidebar.jsx:629`).
  static const String translator =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none"><path d="M5 8l5 5M4 14l6-6 2-3M2 5H14M7 2H8m4.913 15h7.174m-7.174 0L11 21m1.913-4 2.8653-5.991C16.0092 10.5263 16.1246 10.2849 16.2826 10.2086 16.4199 10.1423 16.5801 10.1423 16.7174 10.2086 16.8754 10.2849 16.9908 10.5263 17.2217 11.009L20.087 17m0 0L22 21" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/></svg>';

  /// Exact Live Voice Mode Trigger (`PromptBar.jsx:1053`).
  static const String voice =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 21.2 21.2" fill="none"><rect fill="currentColor" height="6" width="1.2" rx="0.6" ry="0.6" x="0" y="7.6"/><rect fill="currentColor" height="10" width="1.2" rx="0.6" ry="0.6" x="4" y="5.6"/><rect fill="currentColor" height="16" width="1.2" rx="0.6" ry="0.6" x="8" y="2.6"/><rect fill="currentColor" height="10" width="1.2" rx="0.6" ry="0.6" x="12" y="5.6"/><rect fill="currentColor" height="16" width="1.2" rx="0.6" ry="0.6" x="16" y="2.6"/><rect fill="currentColor" height="6" width="1.2" rx="0.6" ry="0.6" x="20" y="7.6"/></svg>';

  /// Exact `CustomUserMicIcon` (`PromptBar.jsx:34`).
  static const String mic =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="144 144 512 512" fill="currentColor"><g><path d="m573.71 408.77c-.20313-8.3633-7.2539-14.914-15.516-14.711-8.3633.20312-14.914 7.2539-14.711 15.516.90625 30.633-12.395 61.867-37.383 88.168-28.719 30.129-69.527 49.273-106.41 49.879h-.20312c-32.648 1.0078-67.309-13.402-95.02-39.598-29.121-27.508-47.055-64.59-47.961-99.25-.20312-8.3633-7.1523-15.012-15.516-14.711-8.3633.20312-14.914 7.1523-14.711 15.516 1.1094 43.227 22.066 87.16 57.434 120.51 29.32 27.609 65.395 44.438 101.16 47.457v14.91c-9.168-.10156-18.34-.30078-27.508-.50391-8.3633-.30078-15.316 6.3477-15.516 14.711-.20312 8.3633 6.3477 15.316 14.711 15.516 14.41.40234 29.02.60547 43.527.60547 14.508 0 29.02-.20312 43.43-.60547 8.3633-.20312 14.914-7.1523 14.711-15.516-.20312-8.3633-7.1523-14.914-15.516-14.711-9.168.30078-18.34.40234-27.508.50391V576.94c40.707-4.8359 82.02-25.895 112.85-58.242 30.531-32.141 46.754-71.137 45.645-109.93z"/><path d="m399.59 519.2c1.3086.10156 2.5195.10156 3.8281.10156 26.703 0 54.008-11.387 75.371-31.738 23.176-21.965 36.477-51.289 36.676-80.406-.20312-38.793-.90625-78.09-2.3164-116.78v-.20312c-1.4102-27.508-14.008-55.82-34.762-77.891-22.371-23.879-50.383-36.273-78.797-35.066-57.938.50391-112.55 55.52-112.75 113.36-1.4102 38.594-2.1172 77.688-2.3164 116.18-1.2109 26.301 9.2695 52.395 29.422 73.656 22.77 24.082 54.812 38.594 85.645 38.793zm-84.84-111.34v-.70703c.20312-38.391.90625-77.387 2.3164-115.88v-.50391c0-41.816 41.109-83.129 83.027-83.43h.60547c.90625 0 1.8125-.10156 2.7188-.10156 41.918 0 77.484 45.242 79.5 84.137 1.4102 38.391 2.1172 77.387 2.3164 115.57-.10156 20.859-10.078 42.219-27.305 58.543-16.523 15.719-37.383 24.285-57.234 23.375h-.60547c-22.57-.10156-47.156-11.387-64.184-29.422-14.508-15.117-22.062-33.453-21.156-51.59z"/></g></svg>';

  /// Exact `VoiceMicMutedSvg` (`VoiceModeIcons.jsx`).
  static const String micMuted =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none"><rect x="9" y="3.2" width="6" height="10.8" rx="3" fill="currentColor" fill-opacity="0.1" stroke="currentColor" stroke-width="1.8"/><path d="M6.2 11.1C6.2 14.2 8.75 16.7 12 16.7C13.38 16.7 14.65 16.22 15.65 15.42" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/><path d="M12 16.9V20.4" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/><path d="M9.2 20.4H14.8" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/><path d="M4.2 4.6L19.8 19.6" stroke="currentColor" stroke-width="1.95" stroke-linecap="round"/></svg>';

  /// Exact `VoiceCaptionsSvg` (`VoiceModeIcons.jsx`).
  static const String captions =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none"><path d="M4.2 7.2C4.2 5.32 5.72 3.8 7.6 3.8H16.4C18.28 3.8 19.8 5.32 19.8 7.2V13.8C19.8 15.68 18.28 17.2 16.4 17.2H11.1L7.3 20.2C6.88 20.53 6.26 20.23 6.26 19.7V17.13C5.06 16.65 4.2 15.34 4.2 13.8V7.2Z" fill="currentColor" fill-opacity="0.16" stroke="currentColor" stroke-width="1.75" stroke-linejoin="round"/><path d="M8 9.2H16" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/><path d="M8 12.6H13.2" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/></svg>';

  /// Exact `VoiceSendSvg` (`VoiceModeIcons.jsx`) / `ArrowUp` (`PromptBar.jsx`).
  static const String send =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none"><path d="M12 19V5.5" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"/><path d="M6.5 10.8L12 5.2L17.5 10.8" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/></svg>';

  /// Lucide `Square` filled (`PromptBar.jsx` stop button).
  static const String stop =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="currentColor"><rect width="12" height="12" x="6" y="6" rx="2.2"/></svg>';

  /// Exact `WorkDocSvg` (`WorkIcons.jsx`).
  static const String canvas =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none"><path d="M7.2 3.8H13.8L18.5 8.5V17.4C18.5 18.95 17.25 20.2 15.7 20.2H7.2C5.65 20.2 4.4 18.95 4.4 17.4V6.6C4.4 5.05 5.65 3.8 7.2 3.8Z" stroke="currentColor" stroke-width="1.8" stroke-linejoin="round"/><path d="M13.6 4V8.8H18.4" stroke="currentColor" stroke-width="1.65" stroke-linejoin="round"/><path d="M8 12.6H15" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" opacity="0.6"/><path d="M8 15.8H12.4" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" opacity="0.6"/></svg>';

  /// Lucide `LayoutGrid` (`Sidebar.jsx` Work interactive apps).
  static const String interactiveApps =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><rect width="7" height="7" x="3" y="3" rx="1"/><rect width="7" height="7" x="14" y="3" rx="1"/><rect width="7" height="7" x="14" y="14" rx="1"/><rect width="7" height="7" x="3" y="14" rx="1"/></svg>';

  /// Exact `EnhancePromptIcon` (Pencil Sparkles, `PromptBar.jsx:953`).
  static const String spark =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M10 3H8"/><path d="m15.007 5.008 3.987 3.986"/><path d="M20 15v4"/><path d="M21.174 6.813a2.82 2.82 0 0 0-3.986-3.987L3.842 16.175a2 2 0 0 0-.5.83l-1.321 4.352a.5.5 0 0 0 .623.622l4.353-1.32a2 2 0 0 0 .83-.497z"/><path d="M22 17h-4"/><path d="M4 5v4"/><path d="M6 7H2"/><path d="M9 2v2"/></svg>';

  /// Exact `Preset: Explain` (Lightbulb, `PromptBar.jsx:291`).
  static const String thinking =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M15 14c.2-1 .7-1.7 1.5-2.5 1-.9 1.5-2.2 1.5-3.5A6 6 0 0 0 6 8c0 1 .2 2.2 1.5 3.5.7.7 1.3 1.5 1.5 2.5"/><path d="M9 18h6"/><path d="M10 22h4"/></svg>';

  /// Exact `App Guide Button Icon` (`Header.jsx:196`).
  static const String guide =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M2.992 16.342a2 2 0 0 1 .094 1.167l-1.065 3.29a1 1 0 0 0 1.236 1.168l3.413-.998a2 2 0 0 1 1.099.092 10 10 0 1 0-4.777-4.719"/><path d="M9.09 9a3 3 0 0 1 5.83 1c0 2-3 3-3 3"/><path d="M12 17h.01"/></svg>';

  /// Exact `WorkDownloadSvg` (`WorkIcons.jsx`).
  static const String update =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none"><path d="M12 4.2V14.8" stroke="currentColor" stroke-width="1.9" stroke-linecap="round"/><path d="M7.8 11L12 15.2L16.2 11" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"/><path d="M4.8 16.4V17.4C4.8 18.73 5.87 19.8 7.2 19.8H16.8C18.13 19.8 19.2 18.73 19.2 17.4V16.4" stroke="currentColor" stroke-width="1.85" stroke-linecap="round"/></svg>';

  /// Exact `CustomSettingsIcon` (`Sidebar.jsx:229`, `SettingsDrawer.jsx`).
  static const String settings =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 -960 960 960" fill="currentColor"><path d="M411.08-118.31q-37.08-7.62-71.85-21.54T273-175.62q-7.69-5.08-11.04-13.38t-1.73-17.61l9.62-43.85q1.38-4.92 1.19-10.69t-4.42-8.92q-3.15-0.77-7-0.96t-9.15,1.19l-43.85,9.62q-9.31,1.62-17.61-1.73T175.62-273q-21.85-31.46-35.77-66.04t-21.54-72.04q-1.62-9.31 1.42-17.61t11.35-13.38l38.23-24.23q6.08-4.31 8.54-7.73t3.08-5.96q-0.62-3.15-3.08-6.27t-8.54-7.42l-38.23-24.23q-8.31-5.08-11.35-13.19t-1.42-17.42q7.62-37.08 21.54-72.04T175.62-687q5.08-7.69 13.38-10.73t17.61-1.42l43.85,9q6.85,1.77 11.27,1.19t7.19-2.12q1.54-2.77 2.12-7.19t-1.19-11.27l-9.62-43.23q-1.62-9.31 1.73-17.92T273-784.38q31.46-21.85 66.04-35.58t72.04-21.35q9.31-1.62 17.61,1.73t13.38,11.65l24.23,37.23q3.15,4.92 5.5,7.69t5.5,4.15q4.85,1.31 9.04-3t7.35-8.85l24.23-37.23q5.08-8.31 13.19-11.65t17.42-1.73q37.08,7.62 72.04,21.35T687-784.38q7.69,5.08 10.73,13.69t1.42,17.92l-9,43.23q-1.38,4.92-1.19,10.89t4.42,9.12q3.15,0.77 7,0.77t9.15-1.38l43.23-9q9.31-1.62 17.92,1.42T784.38-687q21.85,31.46 35.58,66.23t21.35,72.23q1.62,9.31-1.73,17.42t-11.65,13.19l-37.23,24.23q-6.08,4.31-8.85,7.73T778.46-480q0.62,3.15 3.38,6.27t8.85,7.42l37.23,24.23q8.31,5.08 11.65,13.38t1.73,17.61q-7.62,37.08-21.35,71.85T784.38-273q-5.08,7.69-13.69,11.04t-17.92,1.73l-43.23-9.62q-6.85-1.77-11.27-1.19t-7.19,2.12q-1.54,2.77-2.12,6.88t1.19,11.58l9,43.85q1.62,9.31-1.42,17.61T687-175.62q-31.46,21.85-66.23,35.77t-72.23,21.54q-9.31,1.62-17.42-1.42t-13.19-11.35l-24.23-38.23q-3.15-4.92-5.5-7.38t-5.5-3.85q-4.85-1.31-9.04,2.69t-7.35,8.54l-24.23,38.23q-5.08,8.31-13.38,11.35t-17.61,1.42ZM556.85-777.85l-13.08,20q-17.31,26.77-40.96,36.19t-46.96-0.42q-13.08-5.23-23.04-14.88t-17.19-20.88l-12.85-20q-19.23,5.38-40.12,13.62t-39.58,19.15l5.15,23.39q5.23,24.31 0.19,43.11t-17.12,30.88t-30.69,16.81t-42.92-0.5l-23.15-4.54q-10.92,18.69-19.27,38.65t-13.73,40.42l20,13.08q20.69,13.46 30.65,29.96T242.15-480t-9.96,34.11t-30.65,30.27l-20,12.85q5.38,19.85 13.73,40.73t19.27,38.96l23.15-5.15q12.85-2.62 26.62-2.31T291.15-325q23.92,9.85 33.92,33.08t3.15,54.23l-5.15,23.15q18.69,10.92 38.96,19.27t40.73,13.73l12.85-20q17.31-26.77 41.08-36t47.08,0.62q13.08,5.23 22.92,14.38t17.08,21l13.08,20q19.23-5.38 39.81-13.73t39.27-19.27l-4.54-23.15q-5.23-24.31-0.5-42.92t16.81-30.69t30.88-17.31t43.11,0.38l23.77,5.15q10.92-18.69 18.96-38.96t13.42-40.73l-20-12.85q-20.69-13.46-30.35-30.27T717.85-480t9.65-33.81t30.35-29.96l20-13.08q-5.38-19.85-13.62-40.42t-19.15-38.65l-23.39,4.54q-12.85,2.62-26.62,2.62T668.23-634q-23.31-9.85-33.5-33.27t-3.35-54.42l4.54-23.77q-18.69-10.92-38.65-18.96t-40.42-13.42Zm-181,402Q332.69-419 332.69-480t43.15-104.15T480-627.31t104.15,43.15T627.31-480T584.15-375.85T480-332.69T375.85-375.85ZM480-392.69q36.46,0 61.89-25.42T567.31-480t-25.42-61.89T480-567.31t-61.89,25.42T392.69-480t25.42,61.89T480-392.69Z"/></svg>';

  /// Lucide `Trash2` (`Sidebar.jsx`).
  static const String trash =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"><path d="M3 6h18"/><path d="M19 6v14c0 1-1 2-2 2H7c-1 0-2-1-2-2V6"/><path d="M8 6V4c0-1 1-2 2-2h4c1 0 2 1 2 2v2"/><line x1="10" x2="10" y1="11" y2="17"/><line x1="14" x2="14" y1="11" y2="17"/></svg>';

  /// Lucide `Pin` (`Sidebar.jsx`).
  static const String pin =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"><path d="M12 17v5"/><path d="M9 10.76a2 2 0 0 1-1.11 1.79l-1.78.9A2 2 0 0 0 5 15.24V16a1 1 0 0 0 1 1h12a1 1 0 0 0 1-1v-.76a2 2 0 0 0-1.11-1.79l-1.78-.9A2 2 0 0 1 15 10.76V7a1 1 0 0 1 1-1 2 2 0 0 0 0-4H8a2 2 0 0 0 0 4 1 1 0 0 1 1 1z"/></svg>';

  /// Exact `DefaultFolderIcon` (`Sidebar.jsx:204`).
  static const String folder =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="144 144 512 512" fill="currentColor"><path d="m539.95 302.04H427.99l-27.988-27.988h-139.95c-15.395 0-27.988 12.594-27.988 27.988v195.93c0 15.395 12.594 27.988 27.988 27.988h279.89c15.395 0 27.988-12.594 27.988-27.988V330.03c0-15.395-12.594-27.988-27.988-27.988zm0 195.93H260.06V302.04h128.75l27.988 27.988h123.16z"/></svg>';

  /// Exact `OpenFolderIcon` (`Sidebar.jsx:210`).
  static const String openFolder =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="144 144 512 512" fill="currentColor"><path d="m193.44 243.82H294.2l30.227 25.191h231.75v70.535h50.379l-50.379 216.64h-362.74zm342.59 95.727v-50.383H317.14l-30.23-25.191h-73.312v272.06h326.59l41.008-176.33h-322.25v-20.152z"/></svg>';

  /// Exact `CreateFolderIcon` (`Sidebar.jsx:216`).
  static const String createFolder =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none"><path d="M19.5 14V12.5C19.5 10.6144 19.5 9.67157 18.9142 9.08579 18.3284 8.5 17.3856 8.5 15.5 8.5H14.1569C13.3394 8.5 12.9306 8.5 12.5631 8.34776 12.1955 8.19552 11.9065 7.90649 11.3284 7.32843L10.6716 6.67157C10.0935 6.09351 9.80448 5.80448 9.43694 5.65224S8.66065 5.5 7.84315 5.5H7.5c-1.88562 0-2.82843 0-3.41421.58579C3.5 6.67157 3.5 7.61438 3.5 9.5v5c0 1.8856 0 2.8284.58579 3.4142C4.67157 18.5 5.61438 18.5 7.5 18.5H15" stroke="currentColor" stroke-width="1.5"/><path d="M17 18.5h2.5m0 0H22m-2.5 0V21m0-2.5V16" stroke="currentColor" stroke-width="1.5"/></svg>';

  /// Lucide `Sun` (`SettingsDrawer.jsx`).
  static const String sun =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="4"/><path d="M12 2v2"/><path d="M12 20v2"/><path d="m4.93 4.93 1.41 1.41"/><path d="m17.66 17.66 1.41 1.41"/><path d="M2 12h2"/><path d="M20 12h2"/><path d="m6.34 17.66-1.41 1.41"/><path d="m19.07 4.93-1.41 1.41"/></svg>';

  /// Lucide `Moon` (`SettingsDrawer.jsx`).
  static const String moon =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"><path d="M12 3a6 6 0 0 0 9 9 9 9 0 1 1-9-9Z"/></svg>';

  /// Lucide `ChevronRight` (`Sidebar.jsx`).
  static const String chevronRight =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="m9 18 6-6-6-6"/></svg>';

  /// Exact `Picker Trigger Chevron` (`ModelPromptPicker.jsx:391`).
  static const String chevronDown =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.3" stroke-linecap="round" stroke-linejoin="round"><path d="M6 9l6 6 6-6"/></svg>';

  /// Exact `VoiceCloseSvg` (`VoiceModeIcons.jsx`) / Lucide `X`.
  static const String close =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none"><path d="M7.2 7.2L16.8 16.8" stroke="currentColor" stroke-width="2.1" stroke-linecap="round"/><path d="M16.8 7.2L7.2 16.8" stroke="currentColor" stroke-width="2.1" stroke-linecap="round"/></svg>';

  /// Exact `Active Model Checkmark` (`ModelPromptPicker.jsx:276`).
  static const String check =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"><polyline points="20 6 9 17 4 12"/></svg>';

  /// Exact `WorkCopySvg` (`WorkIcons.jsx`).
  static const String copy =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none"><rect x="8.8" y="8.8" width="11.2" height="11.2" rx="2.6" stroke="currentColor" stroke-width="1.8"/><path d="M15.2 8.8V6.6C15.2 5.16 14.04 4 12.6 4H6.6C5.16 4 4 5.16 4 6.6V12.6C4 14.04 5.16 15.2 6.6 15.2H8.8" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/></svg>';

  /// Exact `WorkDownloadSvg` (`WorkIcons.jsx`).
  static const String export =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none"><path d="M12 4.2V14.8" stroke="currentColor" stroke-width="1.9" stroke-linecap="round"/><path d="M7.8 11L12 15.2L16.2 11" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"/><path d="M4.8 16.4V17.4C4.8 18.73 5.87 19.8 7.2 19.8H16.8C18.13 19.8 19.2 18.73 19.2 17.4V16.4" stroke="currentColor" stroke-width="1.85" stroke-linecap="round"/></svg>';

  /// Exact Search Magnifying Glass (`Sidebar.jsx:317`).
  static const String search =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="144 144 512 512" fill="currentColor"><path d="m346.07 211.07c-74.391 0-135.4 60.613-135.4 135.79 0 75.18 60.613 136.19 135.4 136.19 74.785 0 135.4-60.613 135.4-135.79.39453-75.18-60.219-136.19-135.4-136.19zm0 256.63c-66.125 0-119.66-53.922-119.66-120.44 0-66.52 53.531-120.44 119.66-120.44s119.66 53.922 119.66 120.44c.39453 66.516-53.137 120.44-119.66 120.44z"/><path d="m649.54 594.04-137.37-138.15c21.254-32.273 32.273-69.668 32.273-108.63 0-109.82-88.559-199.16-197.98-199.16-109.03 0-197.98 89.742-197.98 199.16 0 109.42 88.953 198.77 197.98 198.77 40.148 0 78.328-11.809 111-34.242l136.97 137.76c1.5742 1.5742 3.543 2.3633 5.5117 2.3633 2.3633 0 4.3281-.78906 5.1172-2.3633l44.477-44.477c3.1484-3.1562 3.1484-7.8789 0-11.027zm-49.594 38.574-136.19-136.58c-1.5742-1.5742-3.543-2.3633-5.5117-2.3633-1.5742 0-3.1484.78906-4.7227 1.9688-31.094 22.828-68.094 35.031-107.06 35.031-100.37 0-182.24-82.262-182.24-183.42s81.867-183.42 182.24-183.42c100.76 0 182.63 82.262 182.63 183.02 0 37.785-11.414 73.996-33.062 105.09-2.3633 3.1484-1.9688 7.4766.78906 10.234l136.19 136.97z"/></svg>';

  /// Lucide `Star`.
  static const String star =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"><path d="M11.525 2.295a.53.53 0 0 1 .95 0l2.31 4.679a2.123 2.123 0 0 0 1.595 1.16l5.166.756a.53.53 0 0 1 .294.904l-3.736 3.638a2.123 2.123 0 0 0-.611 1.878l.882 5.14a.53.53 0 0 1-.771.56l-4.618-2.428a2.122 2.122 0 0 0-1.973 0L6.396 21.01a.53.53 0 0 1-.77-.56l.881-5.139a2.122 2.122 0 0 0-.611-1.879L2.16 9.795a.53.53 0 0 1 .294-.906l5.165-.755a2.122 2.122 0 0 0 1.597-1.16z"/></svg>';

  /// Exact `WorkHistorySvg` (`WorkIcons.jsx`).
  static const String history =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none"><path d="M4.4 12A7.6 7.6 0 1 0 6.8 6.4" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/><path d="M4.2 4.6V7.6H7.2" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/><path d="M12 8.2V12.2L14.8 13.8" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/></svg>';

  /// Lucide `MoreHorizontal` (`Sidebar.jsx`, `LeftMenuDropdown.jsx`).
  static const String more =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="1"/><circle cx="19" cy="12" r="1"/><circle cx="5" cy="12" r="1"/></svg>';

  /// Exact `CloseSidebarIcon` (`Header.jsx:27`, `Sidebar.jsx:243`).
  static const String collapse =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 -960 960 960" fill="currentColor"><path d="M325-295q-12.77,0-21.38-8.62T295-325V-635q0-12.38 8.62-21.19T325-665q12.38,0 21.19,8.81T355-635v310q0,12.77-8.81,21.38T325-295Zm92.92,155q-71.15,0-110.85-2.62t-67.15-16.85q-26.08-13.23-46.65-33.81t-33.81-46.65q-14.23-27.46-16.85-67.15T140-417.92V-541.69q0-71.15 2.62-110.54t16.85-66.85q13.23-26.08 33.81-46.85t46.65-33.62q27.46-14.23 67.15-17.35T417.92-820H541.69q71.15,0 110.35,3.12t67.04,17.35q26.08,12.85 46.85,33.62t33.62,46.85q14.23,27.85 17.35,67.04T820-541.69v123.77q0,71.15-3.12,110.85t-17.35,67.15q-12.85,26.08-33.62,46.65t-46.85,33.81q-27.46,14.23-66.85,16.85T541.69-140H417.92Zm162-236.15L463.39-453.85q-6.69-4.46-10.23-11.46T449.62-480t3.35-14.38t10.42-11.15l116.54-77.31q10.54-6.69 23.11-3.85t18.65,13.38q6.69,10.54 3.65,23t-13.58,19.15L533.54-479l78.23,51.15q10.54,6.69 13.58,18.96t-3.65,22.81q-6.46,10.54-18.85,13.58t-22.92-3.65ZM417.92-200H541.69q60,0 93.31-0.58t56.31-12.19q17.77-8.77 31.96-22.96t22.96-31.96q12-23 12.88-56.62T760-417.92V-541.69q0-60-0.88-93.31t-12.88-56.31q-8.77-17.77-22.96-31.96t-31.96-22.96q-23-12-56.31-12.88T541.69-760H417.92q-60,0-93.62,0.88t-56.62,12.88q-17.77,8.77-31.96,22.96t-22.96,31.96q-11.62,23-12.19,56.31T200-541.69v123.77q0,60 0.58,93.62t12.19,56.62q8.77,18.15 22.77,32.15t32.15,22.77q23,11.62 56.62,12.19T417.92-200Z"/></svg>';

  /// Exact `OpenSidebarIcon` (`Sidebar.jsx:235`).
  static const String expand =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none"><path d="M21.9707 15V9c0-5-2-7-7-7h-6c-5 0-7 2-7 7v6c0 5 2 7 7 7h6c5 0 7-2 7-7z" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"/><path opacity=".4" d="M14.9707 2V22" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"/><path opacity=".4" d="M7.9707 9.43994l2.56 2.55996-2.56 2.56" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"/></svg>';

  /// Lucide `Cloud`.
  static const String cloudSync =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"><path d="M17.5 19H9a7 7 0 1 1 6.71-9h1.79a4.5 4.5 0 1 1 0 9Z"/></svg>';

  /// Exact `All Services External Link Icon` (`Sidebar.jsx:332`).
  static const String linkExternal =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M15 3h6v6"/><path d="M10 14 21 3"/><path d="M18 13v6a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2h6"/></svg>';

  /// Lucide `RefreshCw`.
  static const String refresh =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"><path d="M3 12a9 9 0 0 1 9-9 9.75 9.75 0 0 1 6.74 2.74L21 8"/><path d="M21 3v5h-5"/><path d="M21 12a9 9 0 0 1-9 9 9.75 9.75 0 0 1-6.74-2.74L3 16"/><path d="M8 16H3v5"/></svg>';

  /// Lucide `Volume2`.
  static const String volume =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"><path d="M11 4.7a.7.7 0 0 0-1.2-.5L6.4 7.6A1.4 1.4 0 0 1 5.4 8H3a1 1 0 0 0-1 1v6a1 1 0 0 0 1 1h2.4a1.4 1.4 0 0 1 1 .4l3.4 3.4a.7.7 0 0 0 1.2-.5z"/><path d="M16 9a5 5 0 0 1 0 6"/><path d="M19.36 18.36a9 9 0 0 0 0-12.73"/></svg>';

  /// Lucide `Share2`.
  static const String share =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"><circle cx="18" cy="5" r="3"/><circle cx="6" cy="12" r="3"/><circle cx="18" cy="19" r="3"/><line x1="8.59" x2="15.42" y1="13.51" y2="17.49"/><line x1="15.41" x2="8.59" y1="6.51" y2="10.49"/></svg>';

  /// Lucide `ShieldCheck`.
  static const String shield =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"><path d="M20 13c0 5-3.5 7.5-7.66 8.95a1 1 0 0 1-.67-.01C7.5 20.5 4 18 4 13V6a1 1 0 0 1 1-1c2 0 4.5-1.2 6.24-2.72a1.17 1.17 0 0 1 1.52 0C14.51 3.81 17 5 19 5a1 1 0 0 1 1 1z"/><path d="m9 12 2 2 4-4"/></svg>';

  /// Lucide `Wand2`.
  static const String wand =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"><path d="m21.64 3.64-1.28-1.28a1.21 1.21 0 0 0-1.72 0L2.36 18.64a1.21 1.21 0 0 0 0 1.72l1.28 1.28a1.2 1.2 0 0 0 1.72 0L21.64 5.36a1.2 1.2 0 0 0 0-1.72"/><path d="m14 7 3 3"/><path d="M5 6v4"/><path d="M19 14v4"/><path d="M10 2v2"/><path d="M7 8H3"/><path d="M21 16h-4"/><path d="M11 3H9"/></svg>';

  /// Lucide `Palette`.
  static const String palette =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"><circle cx="13.5" cy="6.5" r=".5" fill="currentColor"/><circle cx="17.5" cy="10.5" r=".5" fill="currentColor"/><circle cx="8.5" cy="7.5" r=".5" fill="currentColor"/><circle cx="6.5" cy="12.5" r=".5" fill="currentColor"/><path d="M12 2C6.5 2 2 6.5 2 12s4.5 10 10 10c.926 0 1.648-.746 1.648-1.688 0-.437-.18-.835-.437-1.125-.29-.289-.438-.652-.438-1.125a1.64 1.64 0 0 1 1.668-1.668h1.996c3.051 0 5.563-2.512 5.563-5.563C22 6.5 17.5 2 12 2Z"/></svg>';

  /// Lucide `KeyRound`.
  static const String key =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"><path d="M2.586 17.414A2 2 0 0 0 2 18.828V21a1 1 0 0 0 1 1h3a1 1 0 0 0 1-1v-1a1 1 0 0 1 1-1h1a1 1 0 0 0 1-1v-1a1 1 0 0 1 1-1h.172a2 2 0 0 0 1.414-.586l.814-.814a6.5 6.5 0 1 0-4-4z"/><circle cx="16.5" cy="7.5" r=".5" fill="currentColor"/></svg>';

  /// Lucide `Globe`.
  static const String globe =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="10"/><path d="M12 2a14.5 14.5 0 0 0 0 20 14.5 14.5 0 0 0 0-20"/><path d="M2 12h20"/></svg>';

  /// Lucide `Keyboard`.
  static const String keyboard =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"><rect width="20" height="14" x="2" y="5" rx="2.5"/><path d="M6 9h.01"/><path d="M10 9h.01"/><path d="M14 9h.01"/><path d="M18 9h.01"/><path d="M6 12h.01"/><path d="M10 12h.01"/><path d="M14 12h.01"/><path d="M18 12h.01"/><path d="M8 15.5h8"/></svg>';

  /// Lucide `Headphones`.
  static const String headphones =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"><path d="M3 14h3a2 2 0 0 1 2 2v3a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-7a9 9 0 0 1 18 0v7a2 2 0 0 1-2 2h-1a2 2 0 0 1-2-2v-3a2 2 0 0 1 2-2h3"/></svg>';

  /// Lucide `Ratio` (`PromptBar.jsx`).
  static const String aspectRatio =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"><rect width="12" height="20" x="6" y="2" rx="2"/><rect width="20" height="12" x="2" y="6" rx="2"/></svg>';

  /// Lucide `UserRound`.
  static const String userProfile =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="8" r="4.5"/><path d="M20 20.5a8 8 0 0 0-16 0"/></svg>';

  static Widget icon(
    String svg, {
    double size = 20,
    Color? color,
  }) {
    return SvgPicture.string(
      svg,
      width: size,
      height: size,
      colorFilter: color != null ? ColorFilter.mode(color, BlendMode.srcIn) : null,
    );
  }
}

class OaIcon extends StatelessWidget {
  const OaIcon(
    this.svg, {
    super.key,
    this.size = 20,
    this.color,
  });

  final String svg;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final resolved =
        color ?? IconTheme.of(context).color ?? Theme.of(context).colorScheme.onSurface;
    return OaIcons.icon(svg, size: size, color: resolved);
  }
}
