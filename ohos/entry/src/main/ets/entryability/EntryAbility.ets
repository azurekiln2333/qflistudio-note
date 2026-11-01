
import {
  FlutterAbility,
  FlutterEngine,
  MethodChannel,
  MethodCall,
  MethodResult,
} from '@ohos/flutter_ohos';
import { systemShare } from '@kit.ShareKit';
import { AbilityConstant, common, Want, ConfigurationConstant } from '@kit.AbilityKit';
import { window, router } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { GeneratedPluginRegistrant } from '../plugins/GeneratedPluginRegistrant';
import { handlePickerCall, isPickerMethod } from './PickerBridge';
import { attachDocumentChannel, CHANNEL_DOCUMENTS, deliverDocument, detachDocumentChannel, queueDocument } from './DocumentBridge';

const CHANNEL_PLATFORM = 'qflistudio/platform';
const CHANNEL_HUAWEI = 'qflistudio/huawei_account';
const OFFLINE_ONLY_CODE = 'OFFLINE_ONLY';
const OFFLINE_ONLY_MESSAGE = 'QFLINote 是离线应用，不提供在线协议、浏览器跳转或账号登录。';

export default class EntryAbility extends FlutterAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    AppStorage.setOrCreate<number>('noteStartupProgress', 0);
    // 文件管理器「打开方式」冷启动：先暂存，Dart 就绪后经 takePending 取走。
    queueDocument(want);
    super.onCreate(want, launchParam);
  }

  onNewWant(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    super.onNewWant(want, launchParam);
    // App 已在运行时再打开文件：直接推给 Dart。
    deliverDocument(want);
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    // 启动遮罩消失后、Flutter 首帧渲染前，引擎初始化期间窗口会露出
    // 默认白底。窗口底色与 Flutter 的 MD3 surface 保持一致。
    try {
      const isDark = this.context.config?.colorMode ===
        ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
      windowStage.getMainWindowSync().setWindowBackgroundColor(
        isDark ? '#FF111418' : '#FFF8F9FF',
      );
    } catch (e) {
      // 设置失败不影响启动（仅深色模式可能出现短暂白闪）。
    }
    super.onWindowStageCreate(windowStage);
  }

  cleanUpFlutterEngine(flutterEngine: FlutterEngine): void {
    detachDocumentChannel();
    super.cleanUpFlutterEngine(flutterEngine);
  }

  configureFlutterEngine(flutterEngine: FlutterEngine) {
    AppStorage.setOrCreate<number>('noteStartupProgress', 0);
    super.configureFlutterEngine(flutterEngine)
    GeneratedPluginRegistrant.registerWith(flutterEngine)

    const abilityContext = this.context as common.UIAbilityContext;

    attachDocumentChannel(new MethodChannel(
      flutterEngine.dartExecutor.getBinaryMessenger(),
      CHANNEL_DOCUMENTS,
    ));

    // 通用平台能力：仅允许本地文档、选择器和系统分享。
    const platformChannel = new MethodChannel(
      flutterEngine.dartExecutor.getBinaryMessenger(),
      CHANNEL_PLATFORM,
    );
    platformChannel.setMethodCallHandler({
      onMethodCall(call: MethodCall, result: MethodResult): void {
        // 在读取参数或路由/系统跳转前关闭共享内核保留的在线入口。
        // 后面的协议路由草稿保留，离线产品不会进入该分支。
        if (call.method === 'openAgreement' || call.method === 'openUrl') {
          result.error(OFFLINE_ONLY_CODE, OFFLINE_ONLY_MESSAGE, null);
          return;
        }
        if (call.method === 'startupProgress') {
          const progress = call.argument('progress') as number;
          if (typeof progress !== 'number' || !Number.isFinite(progress)) {
            result.error('INVALID_PROGRESS', 'Startup progress must be a finite number', null);
            return;
          }
          // 保存最新进度。
          // 原生启动层挂载后读取该值。
          AppStorage.setOrCreate<number>(
            'noteStartupProgress', Math.max(0, Math.min(1, progress)),
          );
          result.success(null);
        } else if (call.method === 'openAgreement') {
          const url = call.argument('url') as string;
          const title = call.argument('title') as string;
          if (typeof url !== 'string' || !url.startsWith('https://')) {
            result.error('INVALID_URL', '协议地址无效', null);
            return;
          }
          router.pushUrl({ url: 'pages/AgreementReader', params: { url, title } })
            .then(() => result.success(null))
            .catch((err: BusinessError) => result.error('AGREEMENT_OPEN_FAILED', `${err.code}: ${err.message}`, null));
        } else if (call.method === 'openUrl') {
          const url = call.argument('url') as string;
          const want: Want = {
            action: 'ohos.want.action.viewData',
            uri: url,
          };
          abilityContext.startAbility(want)
            .then(() => {
              result.success(null);
            })
            .catch((err: BusinessError) => {
              result.error(`${err.code}`, `${err.message}`, null);
            });
        } else if (call.method === 'shareText') {
          // 系统分享面板（Share Kit）：纯文本分享。
          const title = call.argument('title') as string;
          const text = call.argument('text') as string;
          const record: systemShare.SharedRecord = {
            utd: 'general.plain-text',
            content: text,
            title: title,
          };
          const data = new systemShare.SharedData(record);
          const controller = new systemShare.ShareController(data);
          const options: systemShare.ShareControllerOptions = {};
          controller.show(abilityContext, options)
            .then(() => {
              result.success(null);
            })
            .catch((err: BusinessError) => {
              result.error('SHARE_FAILED', `${err.code}: ${err.message}`, null);
            });
        } else if (isPickerMethod(call.method)) {
          handlePickerCall(abilityContext, call, result);
        } else {
          result.notImplemented();
        }
      },
    });

    // 保留共享调用方的通道契约，明确拒绝登录，不创建 Account Kit 请求。
    const huaweiChannel = new MethodChannel(
      flutterEngine.dartExecutor.getBinaryMessenger(),
      CHANNEL_HUAWEI,
    );
    huaweiChannel.setMethodCallHandler({
      onMethodCall(call: MethodCall, result: MethodResult): void {
        if (call.method === 'login') {
          result.error(OFFLINE_ONLY_CODE, OFFLINE_ONLY_MESSAGE, null);
        } else {
          result.notImplemented();
        }
      },
    });
  }
}
