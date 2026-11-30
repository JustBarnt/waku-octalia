import QtQuick 6.10
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import waku.services as S

import qs.Commons
import qs.Widgets

// The leader key's overlay: the keys of the current group of leader.json, drawn with Octalia's
// theme on the screen of the window that was in front. waku's LeaderKey service holds the tree and
// runs the entries; this only draws and forwards keys.
//
//   Esc        close, the focus goes back
//   Backspace  up one group (at the top: close)
//   a click on the dimmed backdrop: close
//   the focus moving elsewhere (Alt+Tab, another program): close, the focus stays there
Variants {
  id: root

  model: Quickshell.screens

  // The screen LeaderKey names, else the first one.
  readonly property string targetScreen: {
    const wanted = S.LeaderKey.screenName;
    const screens = Quickshell.screens;
    for (let i = 0; i < screens.length; ++i) {
      if (screens[i].name === wanted)
        return wanted;
    }
    return screens.length > 0 ? screens[0].name : "";
  }

  delegate: Loader {
    id: windowLoader

    required property ShellScreen modelData

    active: S.LeaderKey.active && modelData.name === root.targetScreen

    sourceComponent: PanelWindow {
      id: overlay

      screen: windowLoader.modelData
      anchors {
        top: true
        bottom: true
        left: true
        right: true
      }
      color: "transparent"

      WlrLayershell.namespace: "octalia-leader-" + (screen?.name || "unknown")
      WlrLayershell.layer: WlrLayer.Overlay
      WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
      WlrLayershell.exclusionMode: ExclusionMode.Ignore

      // Keys go to LeaderKey. Also watches the window: when it loses the focus after having had
      // it, the user went elsewhere, and the overlay closes without taking the focus back.
      Item {
        id: keys

        anchors.fill: parent
        focus: true

        property bool hadFocus: false
        readonly property bool windowActive: Window.active

        onWindowActiveChanged: {
          if (windowActive) {
            hadFocus = true;
          } else if (hadFocus && S.LeaderKey.active) {
            S.LeaderKey.dismiss();
          }
        }

        Keys.onPressed: event => {
          if (event.key === Qt.Key_Escape) {
            S.LeaderKey.cancel();
          } else if (event.key === Qt.Key_Backspace) {
            S.LeaderKey.back();
          } else {
            S.LeaderKey.press(event.text, event.key, event.nativeScanCode, event.modifiers);
          }
          event.accepted = true;
        }
      }

      // Dimmed backdrop: a click closes, as in the launcher.
      Rectangle {
        anchors.fill: parent
        color: Qt.alpha(Color.mSurface, Settings.data.general.dimmerOpacity)

        MouseArea {
          anchors.fill: parent
          onClicked: S.LeaderKey.cancel()
        }
      }

      NDropShadow {
        source: panel
        anchors.fill: panel
        autoPaddingEnabled: true
      }

      Rectangle {
        id: panel

        readonly property var items: S.LeaderKey.items
        readonly property int columns: items.length > 10 ? 3 : (items.length > 5 ? 2 : 1)

        anchors.centerIn: parent
        width: Math.round(content.implicitWidth + Style.margin2L * 2)
        height: Math.round(content.implicitHeight + Style.margin2L * 2)
        radius: Style.radiusL
        color: Qt.alpha(Color.mSurface, Style.effectivePanelOpacity)
        border.color: Style.boxBorderColor
        border.width: Style.borderS

        transform: Translate {
          id: shakeOffset
        }

        // A click on the panel itself must not reach the backdrop.
        MouseArea {
          anchors.fill: parent
        }

        // An unknown key: a short shake.
        SequentialAnimation {
          id: shake

          NumberAnimation {
            target: shakeOffset
            property: "x"
            to: -8
            duration: 40
          }
          NumberAnimation {
            target: shakeOffset
            property: "x"
            to: 8
            duration: 60
          }
          NumberAnimation {
            target: shakeOffset
            property: "x"
            to: -4
            duration: 50
          }
          NumberAnimation {
            target: shakeOffset
            property: "x"
            to: 0
            duration: 40
          }
        }

        Connections {
          target: S.LeaderKey
          function onRejected(text) {
            shake.restart();
          }
        }

        ColumnLayout {
          id: content

          anchors.centerIn: parent
          spacing: Style.marginM

          // Breadcrumbs: Leader › Open › Web
          RowLayout {
            spacing: Style.marginS

            NIcon {
              icon: "keyboard"
              color: Color.mPrimary
            }
            NText {
              text: "Leader"
              color: Color.mPrimary
              pointSize: Style.fontSizeL
              font.weight: Style.fontWeightBold
            }
            Repeater {
              model: S.LeaderKey.path

              RowLayout {
                required property var modelData

                spacing: Style.marginS

                NIcon {
                  icon: "chevron-right"
                  color: Color.mOnSurfaceVariant
                  pointSize: Style.fontSizeM
                }
                NText {
                  text: modelData.label
                  pointSize: Style.fontSizeL
                  font.weight: Style.fontWeightBold
                }
              }
            }
          }

          GridLayout {
            columns: panel.columns
            columnSpacing: Style.marginXL
            rowSpacing: Style.marginS

            Repeater {
              model: panel.items

              RowLayout {
                id: entry

                required property var modelData

                spacing: Style.marginM
                Layout.minimumWidth: Math.round(220 * Style.uiScaleRatio)

                // The key cap.
                Rectangle {
                  Layout.preferredWidth: Math.max(keyText.implicitWidth + Style.margin2S, Math.round(32 * Style.uiScaleRatio))
                  Layout.preferredHeight: Math.round(32 * Style.uiScaleRatio)
                  radius: Style.radiusS
                  color: entry.modelData.isGroup ? Color.mPrimary : Color.mSurfaceVariant
                  border.color: Style.boxBorderColor
                  border.width: Style.borderS

                  NText {
                    id: keyText

                    anchors.centerIn: parent
                    text: entry.modelData.key
                    family: Settings.data.ui.fontFixed || Settings.data.ui.fontDefault
                    font.weight: Style.fontWeightBold
                    color: entry.modelData.isGroup ? Color.mOnPrimary : Color.mOnSurface
                  }
                }

                // The app's own icon when the catalogue knows it, else one for the entry's type.
                Item {
                  Layout.preferredWidth: Math.round(24 * Style.uiScaleRatio)
                  Layout.preferredHeight: Math.round(24 * Style.uiScaleRatio)

                  Image {
                    id: appIcon

                    anchors.fill: parent
                    visible: entry.modelData.appId !== "" && status === Image.Ready
                    source: entry.modelData.appId !== "" ? "image://appicon/" + encodeURIComponent(entry.modelData.appId) : ""
                    sourceSize.width: width * 2
                    sourceSize.height: height * 2
                    asynchronous: true
                    fillMode: Image.PreserveAspectFit
                  }
                  NIcon {
                    anchors.centerIn: parent
                    visible: !appIcon.visible
                    color: entry.modelData.isGroup ? Color.mPrimary : Color.mOnSurfaceVariant
                    icon: {
                      switch (entry.modelData.type) {
                      case "group":
                        return "layout-grid";
                      case "folder":
                        return "folder";
                      case "url":
                        return "link";
                      case "command":
                        return "terminal";
                      case "waku":
                        return "command";
                      default:
                        return "app-window";
                      }
                    }
                  }
                }

                NText {
                  Layout.fillWidth: true
                  text: entry.modelData.label
                }

                // A group: how many entries, and an arrow.
                NText {
                  visible: entry.modelData.isGroup
                  text: entry.modelData.count
                  color: Color.mOnSurfaceVariant
                  pointSize: Style.fontSizeS
                }
                NIcon {
                  visible: entry.modelData.isGroup
                  icon: "chevron-right"
                  color: Color.mOnSurfaceVariant
                  pointSize: Style.fontSizeM
                }
              }
            }
          }

          // leader.json problems: why it did not load, and the entries it skipped.
          NText {
            Layout.maximumWidth: Math.round(520 * Style.uiScaleRatio)
            visible: text !== ""
            wrapMode: Text.WordWrap
            color: Color.mError
            pointSize: Style.fontSizeS
            text: {
              const lines = [];
              if (S.LeaderKey.error !== "")
                lines.push(S.LeaderKey.error);
              for (const issue of S.LeaderKey.issues)
                lines.push(issue);
              return lines.join("\n");
            }
          }
        }
      }
    }
  }
}
