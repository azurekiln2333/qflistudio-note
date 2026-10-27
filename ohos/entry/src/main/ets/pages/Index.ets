
import common from '@ohos.app.ability.common';
import { FlutterPage } from '@ohos/flutter_ohos'

let storage = LocalStorage.getShared()
const EVENT_BACK_PRESS = 'EVENT_BACK_PRESS'

@Component
struct StartupSplash {
  @StorageLink('noteStartupProgress') progress: number = 0;

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Image($r('app.media.icon'))
        .width(96)
        .height(96)
        .objectFit(ImageFit.Contain)
        .borderRadius(24)
        .clip(true)

      Column() {
        Blank()
        Progress({ value: this.progress * 100, total: 100, type: ProgressType.Linear })
          .width('100%')
          .constraintSize({ maxWidth: 420 })
          .style({ strokeWidth: 4, enableSmoothEffect: true, enableScanEffect: true })
          .id('qfli-native-startup-progress')
      }
      .width('100%')
      .height('100%')
      .padding({ left: 32, right: 32, bottom: 48 })
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.start_window_background'))
    .id('qfli-native-startup-splash')
  }
}

@Entry(storage)
@Component
struct Index {
  private context = getContext(this) as common.UIAbilityContext
  @LocalStorageLink('viewId') viewId: string = "";

  @Builder
  startupSplash() {
    StartupSplash()
  }

  build() {
    Column() {
      FlutterPage({ viewId: this.viewId, splashScreenView: this.startupSplash })
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.start_window_background'))
  }

  onBackPress(): boolean {
    this.context.eventHub.emit(EVENT_BACK_PRESS)
    return true
  }
}
