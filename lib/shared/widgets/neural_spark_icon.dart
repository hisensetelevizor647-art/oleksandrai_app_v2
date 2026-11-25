import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart' show SvgPicture;

class AppSvgIcons {
  const AppSvgIcons._();

  static const String sidebarCloseSvg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 -960 960 960" fill="currentColor"><path d="M325-295q-12.77,0-21.38-8.62T295-325V-635q0-12.38 8.62-21.19T325-665q12.38,0 21.19,8.81T355-635v310q0,12.77-8.81,21.38T325-295Zm92.92,155q-71.15,0-110.85-2.62t-67.15-16.85q-26.08-13.23-46.65-33.81t-33.81-46.65q-14.23-27.46-16.85-67.15T140-417.92V-541.69q0-71.15 2.62-110.54t16.85-66.85q13.23-26.08 33.81-46.85t46.65-33.62q27.46-14.23 67.15-17.35T417.92-820H541.69q71.15,0 110.35,3.12t67.04,17.35q26.08,12.85 46.85,33.62t33.62,46.85q14.23,27.85 17.35,67.04T820-541.69v123.77q0,71.15-3.12,110.85t-17.35,67.15q-12.85,26.08-33.62,46.65t-46.85,33.81q-27.46,14.23-66.85,16.85T541.69-140H417.92Zm162-236.15L463.39-453.85q-6.69-4.46-10.23-11.46T449.62-480t3.35-14.38t10.42-11.15l116.54-77.31q10.54-6.69 23.11-3.85t18.65,13.38q6.69,10.54 3.65,23t-13.58,19.15L533.54-479l78.23,51.15q10.54,6.69 13.58,18.96t-3.65,22.81q-6.46,10.54-18.85,13.58t-22.92-3.65ZM417.92-200H541.69q60,0 93.31-0.58t56.31-12.19q17.77-8.77 31.96-22.96t22.96-31.96q12-23 12.88-56.62T760-417.92V-541.69q0-60-0.88-93.31t-12.88-56.31q-8.77-17.77-22.96-31.96t-31.96-22.96q-23-12-56.31-12.88T541.69-760H417.92q-60,0-93.62,0.88t-56.62,12.88q-17.77,8.77-31.96,22.96t-22.96,31.96q-11.62,23-12.19,56.31T200-541.69v123.77q0,60 0.58,93.62t12.19,56.62q8.77,18.15 22.77,32.15t32.15,22.77q23,11.62 56.62,12.19T417.92-200Z"/></svg>';

  static const String newChatSvg = '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M12 3H5a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h14a2 2 0 0 0 2-2v-7"/><path d="M18.375 2.625a1 1 0 0 1 3 3l-9.013 9.014a2 2 0 0 1-.853.505l-2.873.84a.5.5 0 0 1-.62-.62l.84-2.873a2 2 0 0 1 .506-.852z"/></svg>';

  static const String workspaceSvg = '<svg width="24" height="24" viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg"><path opacity=".4" d="M3.5 18V7c0-4 1-5 5-5h7c4 0 5 1 5 5V17C20.5 17.14 20.5 17.28 20.49 17.42" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"/><path d="M6.35 15H20.5v3.5c0 1.93-1.57 3.5-3.5 3.5H7c-1.93 0-3.5-1.57-3.5-3.5V17.85C3.5 16.28 4.78 15 6.35 15z" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"/><path opacity=".4" d="M8 7h8" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"/><path opacity=".4" d="M8 10.5h5" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"/></svg>';

  static const String settingsSvg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 -960 960 960" fill="currentColor"><path d="M411.08-118.31q-37.08-7.62-71.85-21.54T273-175.62q-7.69-5.08-11.04-13.38t-1.73-17.61l9.62-43.85q1.38-4.92 1.19-10.69t-4.42-8.92q-3.15-0.77-7-0.96t-9.15,1.19l-43.85,9.62q-9.31,1.62-17.61-1.73T175.62-273q-21.85-31.46-35.77-66.04t-21.54-72.04q-1.62-9.31 1.42-17.61t11.35-13.38l38.23-24.23q6.08-4.31 8.54-7.73t3.08-5.96q-0.62-3.15-3.08-6.27t-8.54-7.42l-38.23-24.23q-8.31-5.08-11.35-13.19t-1.42-17.42q7.62-37.08 21.54-72.04T175.62-687q5.08-7.69 13.38-10.73t17.61-1.42l43.85,9q6.85,1.77 11.27,1.19t7.19-2.12q1.54-2.77 2.12-7.19t-1.19-11.27l-9.62-43.23q-1.62-9.31 1.73-17.92T273-784.38q31.46-21.85 66.04-35.58t72.04-21.35q9.31-1.62 17.61,1.73t13.38,11.65l24.23,37.23q3.15,4.92 5.5,7.69t5.5,4.15q4.85,1.31 9.04-3t7.35-8.85l24.23-37.23q5.08-8.31 13.19-11.65t17.42-1.73q37.08,7.62 72.04,21.35T687-784.38q7.69,5.08 10.73,13.69t1.42,17.92l-9,43.23q-1.38,4.92-1.19,10.89t4.42,9.12q3.15,0.77 7,0.77t9.15-1.38l43.23-9q9.31-1.62 17.92,1.42T784.38-687q21.85,31.46 35.58,66.23t21.35,72.23q1.62,9.31-1.73,17.42t-11.65,13.19l-37.23,24.23q-6.08,4.31-8.85,7.73T778.46-480q0.62,3.15 3.38,6.27t8.85,7.42l37.23,24.23q8.31,5.08 11.65,13.38t1.73,17.61q-7.62,37.08-21.35,71.85T784.38-273q-5.08,7.69-13.69,11.04t-17.92,1.73l-43.23-9.62q-6.85-1.77-11.27-1.19t-7.19,2.12q-1.54,2.77-2.12,6.88t1.19,11.58l9,43.85q1.62,9.31-1.42,17.61T687-175.62q-31.46,21.85-66.23,35.77t-72.23,21.54q-9.31,1.62-17.42-1.42t-13.19-11.35l-24.23-38.23q-3.15-4.92-5.5-7.38t-5.5-3.85q-4.85-1.31-9.04,2.69t-7.35,8.54l-24.23,38.23q-5.08,8.31-13.38,11.35t-17.61,1.42ZM556.85-777.85l-13.08,20q-17.31,26.77-40.96,36.19t-46.96-0.42q-13.08-5.23-23.04-14.88t-17.19-20.88l-12.85-20q-19.23,5.38-40.12,13.62t-39.58,19.15l5.15,23.39q5.23,24.31 0.19,43.11t-17.12,30.88t-30.69,16.81t-42.92-0.5l-23.15-4.54q-10.92,18.69-19.27,38.65t-13.73,40.42l20,13.08q20.69,13.46 30.65,29.96T242.15-480t-9.96,34.11t-30.65,30.27l-20,12.85q5.38,19.85 13.73,40.73t19.27,38.96l23.15-5.15q12.85-2.62 26.62-2.31T291.15-325q23.92,9.85 33.92,33.08t3.15,54.23l-5.15,23.15q18.69,10.92 38.96,19.27t40.73,13.73l12.85-20q17.31-26.77 41.08-36t47.08,0.62q13.08,5.23 22.92,14.38t17.08,21l13.08,20q19.23-5.38 39.81-13.73t39.27-19.27l-4.54-23.15q-5.23-24.31-0.5-42.92t16.81-30.69t30.88-17.31t43.11,0.38l23.77,5.15q10.92-18.69 18.96-38.96t13.42-40.73l-20-12.85q-20.69-13.46-30.35-30.27T717.85-480t9.65-33.81t30.35-29.96l20-13.08q-5.38-19.85-13.62-40.42t-19.15-38.65l-23.39,4.54q-12.85,2.62-26.62,2.62T668.23-634q-23.31-9.85-33.5-33.27t-3.35-54.42l4.54-23.77q-18.69-10.92-38.65-18.96t-40.42-13.42Zm-181,402Q332.69-419 332.69-480t43.15-104.15T480-627.31t104.15,43.15T627.31-480T584.15-375.85T480-332.69T375.85-375.85ZM480-392.69q36.46,0 61.89-25.42T567.31-480t-25.42-61.89T480-567.31t-61.89,25.42T392.69-480t25.42,61.89T480-392.69Z"/></svg>';

  static const String sidebarOpenSvg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 -960 960 960" fill="currentColor"><path d="M209.62-560q-12.75,0-21.37-8.62T179.62-590q0-12.38 8.62-21.19T209.62-620H750q12.38,0 21.19,8.81T780-589.81t-8.81,21.19T750-560H209.62Zm0,220q-12.75,0-21.37-8.63t-8.62-21.38t8.62-21.37T209.62-400H750q12.38,0 21.19,8.63T780-369.99t-8.81,21.37T750-340H209.62Z"/></svg>';

  static const String temporaryChatSvg = '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M10.1 2.182a10 10 0 0 1 3.8 0"/><path d="M13.9 21.818a10 10 0 0 1-3.8 0"/><path d="M17.609 3.72a10 10 0 0 1 2.69 2.7"/><path d="M2.182 13.9a10 10 0 0 1 0-3.8"/><path d="M20.28 17.61a10 10 0 0 1-2.7 2.69"/><path d="M21.818 10.1a10 10 0 0 1 0 3.8"/><path d="M3.721 6.391a10 10 0 0 1 2.7-2.69"/><path d="m6.163 21.117-2.906.85a1 1 0 0 1-1.236-1.169l.965-2.98"/></svg>';

  static const String ultraThinkingSvg = '<svg viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg"><path d="M11 13V9.75c0-.69036-.5596-1.25-1.25-1.25v0c-.69036 0-1.25.55964-1.25 1.25v0c0 .6904.55964 1.25 1.25 1.25h4.5c.6904 0 1.25-.5596 1.25-1.25v0c0-.69036-.5596-1.25-1.25-1.25v0c-.6904 0-1.25.55964-1.25 1.25V13" stroke="currentColor" stroke-opacity=".5" stroke-linecap="round"/><circle cx="12" cy="9" r="6.5" stroke="currentColor" stroke-opacity=".5"/><path d="M8.85205 15.2539 8.40174 16.1468 8.85205 15.2539zm6.29585 0L14.6976 14.3611 15.1479 15.2539zM18 9c0 2.3418-1.3414 4.3721-3.3024 5.3611L15.5983 16.1468C18.2071 14.831 20 12.1258 20 9H18zM12 3c3.3137 0 6 2.68629 6 6h2c0-4.41828-3.5817-8-8-8V3zM6 9c0-3.31371 2.68629-6 6-6V1C7.58172 1 4 4.58172 4 9H6zm3.30237 5.3611C7.34141 13.3721 6 11.3418 6 9H4c0 3.1258 1.79285 5.831 4.40174 7.1468l.90063-1.7857zM10 18.5v-3H8v3h2zM11.5 20C10.6716 20 10 19.3284 10 18.5H8C8 20.433 9.567 22 11.5 22V20zm1 0h-1v2h1V20zM14 18.5C14 19.3284 13.3284 20 12.5 20v2c1.933 0 3.5-1.567 3.5-3.5H14zm0-3v3h2v-3H14zM8.40174 16.1468C8.1359 16.0127 8 15.7503 8 15.5h2C10 15.0433 9.75248 14.5881 9.30237 14.3611l-.90063 1.7857zm6.29586-1.7857C14.2475 14.5881 14 15.0433 14 15.5h2C16 15.7503 15.8641 16.0127 15.5983 16.1468L14.6976 14.3611z" fill="currentColor"/></svg>';
 
  static const String widgetsGridSvg = '<svg viewBox="0 0 20 20" fill="currentColor" xmlns="http://www.w3.org/2000/svg"><path fill-rule="evenodd" clip-rule="evenodd" d="M6.35352 3.1464L9.35352 6.14642C9.43935 6.25103 9.5 6.36003 9.5 6.50091C9.4998 6.6332 9.44704 6.75988 9.35352 6.85346L6.35352 9.85347C6.14584 10.0609 5.85611 10.0243 5.64648 9.85347L2.64648 6.85346C2.55296 6.75988 2.5002 6.6332 2.5 6.50091C2.5 6.36841 2.55285 6.24017 2.64648 6.14642L5.64648 3.1464C5.8552 2.97421 6.14635 2.93936 6.35352 3.1464ZM6 8.79194L3.70703 6.49994L6 4.20696L8.29297 6.49994L6 8.79194Z"/><path d="M16.8984 3.7509C16.9875 3.90632 16.986 4.09826 16.8955 4.25286L15.5791 6.49994L16.8955 8.74702C16.986 8.90159 16.9874 9.09354 16.8984 9.24898C16.8093 9.40436 16.643 9.49996 16.4638 9.49996H11.5C11.3198 9.49996 11.1532 9.4028 11.0644 9.24605C10.976 9.08949 10.9789 8.89736 11.0713 8.74312L12.417 6.49994L11.0713 4.25676C10.9789 4.1025 10.976 3.91037 11.0644 3.75383C11.1532 3.59717 11.3199 3.49992 11.5 3.49992H16.4638C16.6429 3.51309 16.8055 3.58909 16.8984 3.7509ZM13.4287 6.2431C13.5152 6.4107 13.5166 6.58638 13.4287 6.75678L12.3828 8.49995H15.5918L14.5683 6.75287C14.477 6.59683 14.477 6.40303 14.5683 6.24701L15.5918 4.49993H12.3828L13.4287 6.2431Z"/><path fill-rule="evenodd" clip-rule="evenodd" d="M7.25293 10.9668C7.40708 10.8793 7.59647 10.8801 7.75 10.9687C7.90356 11.0574 7.99869 11.2211 8 11.3984L8.01074 12.8388L9.30762 13.6054C9.42811 13.6994 9.49994 13.8448 9.5 14C9.5 14.1773 9.40587 14.3418 9.25293 14.4316L8.01074 15.1601L7.99512 16.667C7.97406 16.8184 7.88446 16.9536 7.75 17.0312C7.59642 17.1199 7.40713 17.1207 7.25293 17.0332L6 16.3203L4.74707 17.0332C4.59287 17.1207 4.40358 17.1199 4.25 17.0312C4.09643 16.9425 4.00124 16.7789 4 16.6015L3.99023 15.1601L2.74707 14.4316C2.59413 14.3418 2.5 14.1773 2.5 14C2.50006 13.8448 2.57188 13.6994 2.69238 13.6054L3.99023 12.8388L4 11.3984C4.00131 11.2211 4.09644 11.0574 4.25 10.9687C4.40353 10.8793 4.59292 10.8793 4.74707 10.9668L6 11.6787L7.25293 10.9668ZM4.99512 12.2568L5.75293 12.6884C5.90608 12.7754 6.09392 12.7754 6.24707 12.6884L7.00586 12.2568L7.01172 13.1308C7.01308 13.3068 7.10706 13.4695 7.25879 13.5586L8.01172 14L7.25879 14.4414C7.10706 14.5304 7.01315 14.6932 7.01172 14.8691L7.00586 15.7422L6.24707 15.3115C6.09397 15.2246 5.90603 15.2246 5.75293 15.3115L4.99512 15.7422L4.98828 14.8691C4.98703 14.7152 4.91459 14.5716 4.79492 14.4785L3.98926 14L4.74121 13.5586C4.87421 13.4805 4.96267 13.3457 4.9834 13.1953L4.99512 12.2568Z"/><path fill-rule="evenodd" clip-rule="evenodd" d="M14 11C15.6568 11 16.9999 12.3432 17 14C17 15.6568 15.6569 17 14 17C12.3431 17 11 15.6568 11 14C11.0001 12.3432 12.3432 11 14 11ZM12 14C12.0001 12.8955 12.8955 12 14 12C15.1045 12 15.9999 12.8955 16 14C16 15.1045 15.1046 16 14 16C12.8954 16 12 15.1045 12 14Z"/></svg>';
 
  static const String pinToHomeSvg = '<svg viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg"><path opacity=".5" d="M2 12.2039c0-2.28841 0-3.43262.5192-4.38116.5192-.94853 1.46775-1.53723 3.36483-2.71461l2-1.24126C9.88939 2.62229 10.8921 2 12 2s2.1106.62229 4.116 1.86687l2 1.24125c1.8971 1.17739 2.8456 1.76609 3.3648 2.71462C22 8.77128 22 9.91549 22 12.2039V13.725c0 3.9008 0 5.8513-1.1716 7.0631C19.6569 22 17.7712 22 14 22H10c-3.77124 0-5.65685 0-6.82843-1.2119C2 19.5763 2 17.6258 2 13.725V12.2039z" fill="currentColor"/><path d="M12.75 11C12.75 10.5858 12.4142 10.25 12 10.25S11.25 10.5858 11.25 11v2.25H9C8.58579 13.25 8.25 13.5858 8.25 14S8.58579 14.75 9 14.75h2.25V17C11.25 17.4142 11.5858 17.75 12 17.75S12.75 17.4142 12.75 17V14.75H15C15.4142 14.75 15.75 14.4142 15.75 14S15.4142 13.25 15 13.25H12.75V11z" fill="currentColor"/></svg>';
 
  static const String deleteChatSvg = '<svg viewBox="144 144 512 512" fill="currentColor" xmlns="http://www.w3.org/2000/svg"><g><path d="m545.7 242.36H254.35c-12.152-.011719-23.809 4.8086-32.398 13.398-8.5898 8.5938-13.41 20.25-13.398 32.398 0 5.3438 2.125 10.473 5.9023 14.25 3.7812 3.7812 8.9062 5.9023 14.25 5.9023h342.59c5.3438 0 10.473-2.1211 14.25-5.9023 3.7812-3.7773 5.9023-8.9062 5.9023-14.25-.011718-12.133-4.8359-23.766-13.41-32.352-8.5742-8.582-20.203-13.418-32.336-13.445z"/><path d="m281.5 597.54c1.2617 10.98 6.5156 21.117 14.766 28.473 8.25 7.3594 18.918 11.426 29.973 11.43h147.52c11.047-.003906 21.707-4.0742 29.949-11.434 8.2422-7.3594 13.488-17.492 14.738-28.469l30.633-268.53h-298.16zm172.05-224.09h20.504v203.94H453.55zm-63.633 0h20.152v203.94h-20.152zm-63.68 0h20.504v203.94h-20.707z"/><path d="m468.37 192.78c0-8.0156-3.1875-15.707-8.8555-21.375s-13.359-8.8516-21.375-8.8516h-76.227c-8.0156 0-15.707 3.1836-21.375 8.8516-5.668 5.668-8.8516 13.359-8.8516 21.375v29.07h136.68z"/></g></svg>';
 
  static const String renameChatSvg = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" xmlns="http://www.w3.org/2000/svg"><path d="M9 5h5m0 0h5M14 5V19M9 19h5m0 0h5"/><path d="M11 9H4C2.89543 9 2 9.89543 2 11v4h9"/><path d="M17 15h3c1.1046 0 2-.8954 2-2V9H17"/></svg>';
 
  static const String backToChatSvg = '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M2.992 16.342a2 2 0 0 1 .094 1.167l-1.065 3.29a1 1 0 0 0 1.236 1.168l3.413-.998a2 2 0 0 1 1.099.092 10 10 0 1 0-4.777-4.719"/><path d="m10 15-3-3 3-3"/><path d="M7 12h8a2 2 0 0 1 2 2v1"/></svg>';
 
  static const String toolCaseSvg = '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M10 15h4"/><path d="m14.817 10.995-.971-1.45 1.034-1.232a2 2 0 0 0-2.025-3.238l-1.82.364L9.91 3.885a2 2 0 0 0-3.625.748L6.141 6.55l-1.725.426a2 2 0 0 0-.19 3.756l.657.27"/><path d="m18.822 10.995 2.26-5.38a1 1 0 0 0-.557-1.318L16.954 2.9a1 1 0 0 0-1.281.533l-.924 2.122"/><path d="M4 12.006A1 1 0 0 1 4.994 11H19a1 1 0 0 1 1 1v7a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2z"/></svg>';
 
  static const String studioImageSvg = '<svg viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg"><path d="M9 22h6c5 0 7-2 7-7V9c0-5-2-7-7-7H9C4 2 2 4 2 9v6c0 5 2 7 7 7z" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"/><path opacity=".4" d="M9 10C10.1046 10 11 9.10457 11 8c0-1.10457-.8954-2-2-2-1.10457 0-2 .89543-2 2 0 1.10457.89543 2 2 2z" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"/><path opacity=".4" d="M2.66992 18.9501l4.93-3.31C8.38992 15.1101 9.52992 15.1701 10.2399 15.7801L10.5699 16.0701C11.3499 16.7401 12.6099 16.7401 13.3899 16.0701l4.16-3.57c.78-.67 2.04-.67 2.82 0l1.63 1.4" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"/></svg>';
 
  static const String translateSvg = '<svg viewBox="0 0 32 32" fill="currentColor" xmlns="http://www.w3.org/2000/svg"><path d="M27.85 29H30L24 14H21.65l-6 15H17.8l1.6-4h6.85zM20.2 23l2.62-6.56L25.45 23z"/><path d="M18 7V5H11V2H9V5H2V7H12.74a14.71 14.71 0 01-3.19 6.18A13.5 13.5 0 017.26 9H5.16a16.47 16.47 0 003 5.58A16.84 16.84 0 013 18l.75 1.86A18.47 18.47 0 009.53 16a16.92 16.92 0 005.76 3.84L16 18a14.48 14.48 0 01-5.12-3.37A17.64 17.64 0 0014.8 7z"/></svg>';
 
  static const String searchGlobeSvg = '<svg viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg"><path d="M21.79 20.76 21.07 20.04C21.44 19.48 21.66 18.8 21.66 18.08c0-1.98-1.6-3.58-3.58-3.58-1.98 0-3.58 1.6-3.58 3.58 0 1.98 1.6 3.58 3.58 3.58.73 0 1.4-.22 1.96-.59L20.76 21.79C20.9 21.93 21.09 22 21.27 22 21.46 22 21.64 21.93 21.78 21.79 22.07 21.5 22.07 21.04 21.79 20.76z" fill="currentColor"/><path opacity=".4" d="M2.02977 14.6299C2.02977 14.6599 2.00977 14.6999 2.00977 14.7299c.92 1.84 2.42001 3.35 4.26001 4.26C6.29978 18.9899 6.33977 18.9699 6.36977 18.9699c-.34-1.16-.6-2.35-.79-3.54C4.37977 15.2299 3.18977 14.9699 2.02977 14.6299z" fill="currentColor"/><path opacity=".4" d="M19.0701 6.42993C18.1301 4.45993 16.5401 2.86994 14.5801 1.93994 14.9401 3.12994 15.2401 4.34995 15.4401 5.56995 16.6601 5.76995 17.8801 6.05993 19.0701 6.42993z" fill="currentColor"/><path opacity=".4" d="M1.92969 6.43002C3.12969 6.07002 4.3497 5.77004 5.5697 5.57004c.2-1.19.45-2.37.79-3.53C6.3297 2.04004 6.28969 2.02002 6.25969 2.02002c-1.88.93-3.41 2.5-4.33 4.41z" fill="currentColor"/><path opacity=".4" d="M13.8197 5.36023C13.5797 4.06023 13.2797 2.76024 12.8497 1.50024 12.8297 1.43024 12.8297 1.37025 12.8197 1.29025 12.0797 1.11025 11.2997.990234 10.4997.990234c-.81001 0-1.58001.110016-2.33001.300016C8.15969 1.36025 8.16969 1.42024 8.14969 1.50024c-.42 1.26-.73 2.55999-.97 3.85999C9.38969 5.12023 11.6097 5.12023 13.8197 5.36023z" fill="currentColor"/><path opacity=".4" d="M5.36023 7.18018c-1.31.24-2.6.54-3.86.97C1.43023 8.17018 1.37022 8.17018 1.29022 8.18018c-.18.74-.299986 1.52-.299986 2.32002 0 .81.109986 1.58.299986 2.33C1.36022 12.8402 1.42023 12.8302 1.50023 12.8502 2.76023 13.2702 4.05023 13.5802 5.36023 13.8202 5.12023 11.6102 5.12023 9.39018 5.36023 7.18018z" fill="currentColor"/><path opacity=".4" d="M19.7009 8.18018C19.6309 8.18018 19.5709 8.17018 19.4909 8.15018 18.2309 7.73018 16.9309 7.42018 15.6309 7.18018c.25 2.21.25 4.43002 0 6.63002C16.9309 13.5702 18.2309 13.2702 19.4909 12.8402 19.5609 12.8202 19.6209 12.8302 19.7009 12.8202 19.8809 12.0702 20.0009 11.3002 20.0009 10.4902 20.0009 9.70017 19.8909 8.93018 19.7009 8.18018z" fill="currentColor"/><path opacity=".4" d="M7.17969 15.6401c.24 1.31.54 2.6.97 3.86C8.16969 19.5701 8.15969 19.6301 8.16969 19.7101 8.91969 19.8901 9.68969 20.0101 10.4997 20.0101 11.2997 20.0101 12.0797 19.9001 12.8197 19.7101 12.8297 19.6401 12.8297 19.5801 12.8497 19.5001c.42-1.26.73-2.55.97-3.86C12.7197 15.7601 11.6097 15.8501 10.4997 15.8501 9.38969 15.8401 8.27969 15.7601 7.17969 15.6401z" fill="currentColor"/><path opacity=".4" d="M6.94961 6.9501c-.3 2.36-.3 4.74 0 7.11C9.30961 14.3601 11.6896 14.3601 14.0596 14.0601 14.3596 11.7001 14.3596 9.3201 14.0596 6.9501c-2.37-.3-4.74999-.3-7.10999 0z" fill="currentColor"/></svg>';
 
  static const String connectorsSvg = '<svg viewBox="144 144 512 512" fill="currentColor" xmlns="http://www.w3.org/2000/svg"><g><path d="m527.89 266.07h-51.84c-1.2734 0-2.3047-1.0312-2.3047-2.3047v-73.762c-.023438-4.2812-1.6758-8.3906-4.6211-11.492-2.9453-3.1016-6.9648-4.9648-11.238-5.2031-4.4609-.35938-8.8789 1.1289-12.215 4.1172-3.3359 2.9844-5.3047 7.207-5.4453 11.68v74.66c0 1.2734-1.0352 2.3047-2.3086 2.3047h-75.844c-1.2734 0-2.3047-1.0312-2.3047-2.3047v-73.762c-.023438-4.2812-1.6758-8.3906-4.625-11.492-2.9453-3.1016-6.9648-4.9648-11.234-5.207-4.4648-.35547-8.8789 1.1328-12.215 4.1211-3.3398 2.9844-5.3086 7.207-5.4492 11.68v74.66c0 1.2734-1.0312 2.3047-2.3047 2.3047h-50.91c-4.2344-.18359-8.3828 1.2344-11.621 3.9727-3.2344 2.7383-5.3203 6.5977-5.832 10.805-.11719 4.4102 1.5859 8.6758 4.7148 11.789 3.125 3.1133 7.3945 4.8047 11.805 4.6719h254.86c4.2344.18359 8.3867-1.2344 11.621-3.9727 3.2383-2.7383 5.3203-6.5977 5.8359-10.809.11328-4.4102-1.5898-8.6719-4.7148-11.785-3.1289-3.1133-7.3984-4.8047-11.809-4.6719z"/><path d="m518.08 311.57H281.93c-.63672.011719-1.2422.27734-1.6797.73828-.43359.46094-.66406 1.082-.63672 1.7188 4.2656 91.484 29.621 116.45 65.246 125.56 1.0156.25391 1.7305 1.1641 1.7344 2.2109v20.75c.17578 7.5469 2.9961 14.789 7.9727 20.465 4.9727 5.6758 11.785 9.4258 19.242 10.59 1.0977.18359 1.9023 1.1289 1.9141 2.2383v128.57c0 .61328.24609 1.1992.67578 1.6328.43359.42969 1.0195.67188 1.6289.67188h43.949c.60938 0 1.1953-.24219 1.6289-.67188.43359-.43359.67578-1.0195.67578-1.6328v-128.9c.003906-1.043.71484-1.9453 1.7266-2.1953 14.566-3.8672 27.41-16.148 27.41-30.77v-20.75c.003907-1.0469.71875-1.957 1.7344-2.2109 35.621-9.1133 60.98-34.074 65.242-125.56.027344-.63672-.19922-1.2578-.63672-1.7188-.4375-.46094-1.043-.72656-1.6758-.73828z"/></g></svg>';
 
  static const String terminalCodeSvg = '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 19h8"/><path d="m4 17 6-6-6-6"/></svg>';
 
  static const String testChecklistSvg = '<svg viewBox="144 144 512 512" fill="currentColor" xmlns="http://www.w3.org/2000/svg"><g><path d="m274.55 270.02-23.68 23.68-7.0547-7.0547c-5.0391-5.0391-13.098-5.0391-18.137 0-5.0391 5.0391-5.0391 13.098 0 18.137l16.121 16.625c2.5195 2.5195 5.543 4.0312 9.0703 4.0312s6.5508-1.5117 9.0703-4.0312l32.746-32.746c5.0391-5.0391 5.0391-13.098 0-18.137-5.0391-5.543-13.098-5.543-18.137-.50391z"/><path d="m274.55 340.05-23.68 23.68-7.0547-7.5586c-5.0391-5.0391-13.098-5.0391-18.137 0-5.0391 5.0391-5.0391 13.098 0 18.137l16.121 16.121c2.5195 2.5195 6.0469 4.0312 9.0703 4.0312s6.5508-1.5117 9.0703-4.0312l32.746-32.746c5.0391-5.0391 5.0391-13.098 0-18.137-5.0391-4.5352-13.098-4.5352-18.137.50391z"/><path d="m274.55 409.57-23.68 23.68-7.0547-7.5586c-5.0391-5.0391-13.098-5.0391-18.137 0-5.0391 5.0391-5.0391 13.098 0 18.137l16.121 16.625c2.5195 2.5195 5.543 4.0312 9.0703 4.0312s6.5508-1.5117 9.0703-4.0312l32.746-32.746c5.0391-5.0391 5.0391-13.098 0-18.137-5.0391-5.0391-13.098-5.0391-18.137 0z"/><path d="m274.55 479.1-23.68 23.68-7.0547-7.5586c-5.0391-5.0391-13.098-5.0391-18.137 0-5.0391 5.0391-5.0391 13.098 0 18.137l16.121 16.121c2.5195 2.5195 6.0469 4.0312 9.0703 4.0312s6.5508-1.5117 9.0703-4.0312l32.746-32.746c5.0391-5.0391 5.0391-13.098 0-18.137-5.0391-4.5352-13.098-4.5352-18.137.50391z"/><path d="m334 308.81h93.707c7.0547 0 13.098-5.543 13.098-13.098 0-7.5586-5.543-13.098-13.098-13.098L334 282.61c-7.0547 0-13.098 5.543-13.098 13.098 0 7.5586 6.043 13.1 13.098 13.1z"/><path d="m334 378.34h93.707c7.0547 0 13.098-5.543 13.098-13.098 0-7.5586-5.543-13.098-13.098-13.098L334 352.14c-7.0547 0-13.098 5.543-13.098 13.098 0 7.5586 6.043 13.1 13.098 13.1z"/><path d="m334 447.86h85.145c7.0547 0 13.098-5.543 13.098-13.098 0-7.0547-5.543-13.098-13.098-13.098H334c-7.0547 0-13.098 5.543-13.098 13.098 0 7.0547 6.043 13.098 13.098 13.098z"/><path d="m374.3 491.69h-40.305c-7.0547 0-13.098 5.543-13.098 13.098 0 7.5586 5.543 13.098 13.098 13.098H374.3c7.0547 0 13.098-5.543 13.098-13.098 0-7.5547-6.043-13.098-13.098-13.098z"/><path d="m639.31 353.14c-.50391-6.0469-3.0234-11.586-8.0625-16.121l-24.688-21.664c-4.5352-4.0312-10.578-6.0469-16.625-5.543s-11.586 3.0234-16.121 8.0625l-67.512 77.586v-184.9c0-7.0547-5.543-13.098-13.098-13.098h-319.41c-7.0547 0-13.098 5.543-13.098 13.098v379.37c0 7.0547 5.543 13.098 13.098 13.098h319.92c7.0547 0 13.098-5.543 13.098-13.098v-74.059l127.46-146.11c3.5273-4.5352 5.543-10.578 5.0391-16.625zM444.84 505.29l4.5352-5.0391 20.656 18.137-4.5352 5.0391-26.199 9.0703zm41.816-6.5469L466 480.6061l92.699-106.3 20.656 18.137zm-300.27 78.09v-353.68h294.23v201.52l-55.418 63.984c-2.5195 3.0234-4.5352 6.5508-5.0391 10.578l-7.0547 34.258c-1.5117 7.5586 1.0078 15.617 7.0547 20.656 4.0312 3.5273 9.0703 5.543 14.609 5.543 2.5195 0 5.0391-.50391 7.0547-1.0078l33.25-11.586c2.0156-.50391 4.0312-2.0156 6.0469-3.0234v32.242l-294.73.003906zm410.1-204.04-20.656-18.137 15.617-18.137 20.656 18.137z"/></g></svg>';
 
  static const String sidebarMessageCircleSvg = '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" class="lucide lucide-message-circle-icon lucide-message-circle"><path d="M2.992 16.342a2 2 0 0 1 .094 1.167l-1.065 3.29a1 1 0 0 0 1.236 1.168l3.413-.998a2 2 0 0 1 1.099.092 10 10 0 1 0-4.777-4.719"/></svg>';

  static const String pencilSparklesSvg = '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" class="lucide lucide-pencil-sparkles-icon lucide-pencil-sparkles"><path d="M10 3H8"/><path d="m15.007 5.008 3.987 3.986"/><path d="M20 15v4"/><path d="M21.174 6.813a2.82 2.82 0 0 0-3.986-3.987L3.842 16.175a2 2 0 0 0-.5.83l-1.321 4.352a.5.5 0 0 0 .623.622l4.353-1.32a2 2 0 0 0 .83-.497z"/><path d="M22 17h-4"/><path d="M4 5v4"/><path d="M6 7H2"/><path d="M9 2v2"/></svg>';
 
  static const String testFormatSwitchSvg = '<svg viewBox="144 144 512 512" fill="currentColor" xmlns="http://www.w3.org/2000/svg"><g><path d="m459.95 292.69h-106.3c-26.703 0-48.367 21.664-48.367 48.367 0 26.703 21.664 48.367 48.367 48.367h106.3c26.703 0 48.367-21.664 48.367-48.367-.003906-26.703-21.668-48.367-48.367-48.367zm0 91.188h-106.3c-23.68 0-43.328-19.145-43.328-43.328s19.145-43.328 43.328-43.328h106.3c23.68 0 43.328 19.145 43.328 43.328s-19.648 43.328-43.328 43.328z"/><path d="m387.91 340.55c0 18.918-15.336 34.258-34.258 34.258-18.922 0-34.258-15.34-34.258-34.258 0-18.922 15.336-34.262 34.258-34.262 18.922 0 34.258 15.34 34.258 34.262"/><path d="m459.95 411.08h-106.3c-26.703 0-48.367 21.664-48.367 48.367s21.664 48.367 48.367 48.367h106.3c26.703 0 48.367-21.664 48.367-48.367-.003906-26.703-21.668-48.367-48.367-48.367zm0 91.191h-106.3c-23.68 0-43.328-19.145-43.328-43.328 0-24.184 19.145-43.328 43.328-43.328h106.3c23.68 0 43.328 19.145 43.328 43.328 0 24.184-19.648 43.328-43.328 43.328z"/><path d="m494.21 459.45c0 18.918-15.34 34.258-34.258 34.258-18.922 0-34.262-15.34-34.262-34.258 0-18.922 15.34-34.262 34.262-34.262 18.918 0 34.258 15.34 34.258 34.262"/></g></svg>';
 
  static const String share2Svg = '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="18" cy="5" r="3"/><circle cx="6" cy="12" r="3"/><circle cx="18" cy="19" r="3"/><line x1="8.59" x2="15.42" y1="13.51" y2="17.49"/><line x1="15.41" x2="8.59" y1="6.51" y2="10.49"/></svg>';
 
  static const String voiceWaveBarSvg = '<svg viewBox="0 0 24 24" fill="currentColor" xmlns="http://www.w3.org/2000/svg"><rect x="3" y="9" width="2" height="6" rx="1"/><rect x="7" y="6" width="2" height="12" rx="1"/><rect x="11" y="3" width="2" height="18" rx="1"/><rect x="15" y="6" width="2" height="12" rx="1"/><rect x="19" y="9" width="2" height="6" rx="1"/></svg>';
 
  static const String arrowUpSendSvg = '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="m5 12 7-7 7 7"/><path d="M12 19V5"/></svg>';
 
  static const String stopSquareSvg = '<svg viewBox="0 0 24 24" fill="currentColor" xmlns="http://www.w3.org/2000/svg"><rect x="4" y="4" width="16" height="16" rx="3"/></svg>';
 
  static const String microphoneSvg = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" xmlns="http://www.w3.org/2000/svg"><path d="M12 2a3 3 0 0 0-3 3v7a3 3 0 0 0 6 0V5a3 3 0 0 0-3-3Z"/><path d="M19 10v2a7 7 0 0 1-14 0v-2"/><line x1="12" x2="12" y1="19" y2="22"/><line x1="8" x2="16" y1="22" y2="22"/></svg>';
 
  static const String plusIconSvg = '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M5 12h14"/><path d="M12 5v14"/></svg>';

  static const String expandPromptSvg = '<svg viewBox="144 144 512 512" fill="currentColor" xmlns="http://www.w3.org/2000/svg"><path d="m601.52 234.79v177.8c0 6.957-5.6406 12.594-12.598 12.594-6.9531 0-12.594-5.6367-12.594-12.594v-177.8c0-6.1445-4.9805-11.125-11.125-11.125h-177.8c-6.957 0-12.594-5.6367-12.594-12.594 0-6.957 5.6367-12.594 12.594-12.594h177.8c9.6289 0 18.867 3.8242 25.68 10.637 6.8086 6.8086 10.637 16.047 10.637 25.676zM412.59 576.54l-177.8.003907c-6.1445 0-11.125-4.9805-11.125-11.129v-178.01c0-6.957-5.6367-12.594-12.594-12.594-6.957 0-12.594 5.6367-12.594 12.594v177.8c0 9.6289 3.8242 18.867 10.637 25.68 6.8086 6.8086 16.047 10.637 25.676 10.637h177.8c6.957 0 12.594-5.6406 12.594-12.598 0-6.9531-5.6367-12.594-12.594-12.594z"/></svg>';

  static const String temporaryChatGhostSvg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><path d="M8.5 3.6a9.5 9.5 0 0 1 7 0"/><path d="M18.9 6.2a9.5 9.5 0 0 1 2.4 5.8"/><path d="M20.3 15.8a9.5 9.5 0 0 1-5.3 5.2"/><path d="M11 21.4a9.5 9.5 0 0 1-4.8-1.4L3 21l1-3.2A9.5 9.5 0 0 1 5.1 6.2"/><path d="M8.5 11.5h7"/><circle cx="9.8" cy="14" r="1" fill="currentColor"/><circle cx="14.2" cy="14" r="1" fill="currentColor"/></svg>';

  static const String guideSparkleBookSvg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><path d="M4 5.5A2.5 2.5 0 0 1 6.5 3H11v16H6.5A2.5 2.5 0 0 0 4 21.5z"/><path d="M20 5.5A2.5 2.5 0 0 0 17.5 3H13v16h4.5a2.5 2.5 0 0 1 2.5 2.5z"/><path d="M16.5 7.5 17 9l1.5.5-1.5.5-.5 1.5-.5-1.5L14.5 9.5 16 9z" fill="currentColor" stroke="none"/></svg>';

  static const String modeChatSvg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><path d="M7.9 20A9 9 0 1 0 4 16.1L2 22Z"/><path d="M12 8.5v5"/><path d="M9.5 11h5"/></svg>';

  static const String modeWorkSvg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="7" width="18" height="13" rx="3"/><path d="M8 7V5a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v2"/><path d="M3 12.5h18"/><circle cx="12" cy="12.5" r="1.2" fill="currentColor"/></svg>';

  static const String modeCodeSvg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="4" width="18" height="16" rx="3"/><path d="m9.5 10-2.5 2 2.5 2"/><path d="m14.5 10 2.5 2-2.5 2"/><path d="m12.8 9-1.6 6"/></svg>';

  static const String modeLearnSvg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><path d="M2 10 12 5l10 5-10 5z"/><path d="M6 12v5c0 1.7 2.7 3 6 3s6-1.3 6-3v-5"/><path d="M22 10v6"/></svg>';

  static const String voiceLiveOrbSvg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><path d="M4 10v4"/><path d="M8 7v10"/><path d="M12 4v16"/><path d="M16 7v10"/><path d="M20 10v4"/></svg>';

  static const String appHelpQuestionSvg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"><path d="M14.33 3.31A9 9 0 1 0 20.69 9.67"/><path d="M18.5 2.5 19.2 4.8 21.5 5.5 19.2 6.2 18.5 8.5 17.8 6.2 15.5 5.5 17.8 4.8Z" fill="currentColor" stroke="none"/><path d="M9.6 9.6a2.5 2.5 0 0 1 4.8.8c0 1.6-2.4 2.1-2.4 3.5"/><circle cx="12" cy="17" r="1.05" fill="currentColor" stroke="none"/></svg>';

  static const String chatModeUniqueSvg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"><path d="M9.5 8.5V5.5A2.5 2.5 0 0 1 12 3h6.5A2.5 2.5 0 0 1 21 5.5v6a2.5 2.5 0 0 1-2.5 2.5H16"/><path d="M5.5 8.5h8A2.5 2.5 0 0 1 16 11v5a2.5 2.5 0 0 1-2.5 2.5H8.2L4.2 21.2V18.3A2.5 2.5 0 0 1 3 16v-5a2.5 2.5 0 0 1 2.5-2.5Z"/><circle cx="7.6" cy="13.5" r="0.95" fill="currentColor" stroke="none"/><circle cx="11.4" cy="13.5" r="0.95" fill="currentColor" stroke="none"/></svg>';

  static const String workModeUniqueSvg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="3" width="7.8" height="10" rx="2.2"/><rect x="13.2" y="3" width="7.8" height="6.5" rx="2.1"/><rect x="13.2" y="12" width="7.8" height="9" rx="2.2"/><rect x="3" y="15.5" width="7.8" height="5.5" rx="2"/><path d="M5.4 6.6h3"/><path d="M5.4 9.4h2"/></svg>';

  static Widget icon(
    String svgString, {
    double size = 22,
    Color? color,
  }) {
    return SvgPicture.string(
      svgString,
      width: size,
      height: size,
      colorFilter: color != null ? ColorFilter.mode(color, BlendMode.srcIn) : null,
    );
  }
}

class NeuralSparkIcon extends StatelessWidget {
  const NeuralSparkIcon({super.key, this.size = 28});

  final double size;

  @override
  Widget build(BuildContext context) {
    return ShaderMask(
      shaderCallback: (bounds) => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Colors.red.shade500,
          Colors.amber.shade500,
          Colors.green.shade500,
          Colors.blue.shade500,
        ],
      ).createShader(bounds),
      child: Icon(Icons.auto_awesome_rounded, size: size, color: Colors.white),
    );
  }
}

class DottedComposeIcon extends StatelessWidget {
  const DottedComposeIcon({super.key, this.size = 30});

  final double size;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurface;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Icon(Icons.blur_on_rounded, size: size, color: color),
          Icon(Icons.edit_rounded, size: size * .54, color: color),
        ],
      ),
    );
  }
}

class UkrainianDualCubeSpinner extends StatefulWidget {
  const UkrainianDualCubeSpinner({super.key, this.size = 36});

  final double size;

  @override
  State<UkrainianDualCubeSpinner> createState() => _UkrainianDualCubeSpinnerState();
}

class _UkrainianDualCubeSpinnerState extends State<UkrainianDualCubeSpinner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Offset _getUpOffset(double t, double cubeSize) {
    if (t < 0.25) {
      final p = Curves.easeInOutCubic.transform(t / 0.25);
      return Offset(-cubeSize * p, 0);
    } else if (t < 0.5) {
      final p = Curves.easeInOutCubic.transform((t - 0.25) / 0.25);
      return Offset(-cubeSize, -cubeSize * p);
    } else if (t < 0.75) {
      final p = Curves.easeInOutCubic.transform((t - 0.5) / 0.25);
      return Offset(-cubeSize + (cubeSize * p), -cubeSize);
    } else {
      final p = Curves.easeInOutCubic.transform((t - 0.75) / 0.25);
      return Offset(0, -cubeSize + (cubeSize * p));
    }
  }

  Offset _getDownOffset(double t, double cubeSize) {
    if (t < 0.25) {
      final p = Curves.easeInOutCubic.transform(t / 0.25);
      return Offset(cubeSize * p, 0);
    } else if (t < 0.5) {
      final p = Curves.easeInOutCubic.transform((t - 0.25) / 0.25);
      return Offset(cubeSize, cubeSize * p);
    } else if (t < 0.75) {
      final p = Curves.easeInOutCubic.transform((t - 0.5) / 0.25);
      return Offset(cubeSize - (cubeSize * p), cubeSize);
    } else {
      final p = Curves.easeInOutCubic.transform((t - 0.75) / 0.25);
      return Offset(0, cubeSize - (cubeSize * p));
    }
  }

  @override
  Widget build(BuildContext context) {
    final cubeSize = widget.size * 0.4;
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          final t = _controller.value;
          final upOffset = _getUpOffset(t, cubeSize);
          final downOffset = _getDownOffset(t, cubeSize);

          return Stack(
            alignment: Alignment.center,
            children: [
              // Blue cube
              Transform.translate(
                offset: upOffset,
                child: Container(
                  width: cubeSize,
                  height: cubeSize,
                  decoration: BoxDecoration(
                    color: const Color(0xFF005BBA),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              // Yellow cube
              Transform.translate(
                offset: downOffset,
                child: Container(
                  width: cubeSize,
                  height: cubeSize,
                  decoration: BoxDecoration(
                    color: const Color(0xFFFED500),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

