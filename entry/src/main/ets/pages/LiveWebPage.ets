import web_webview from '@ohos.web.webview';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { Spacing } from '../common/Theme';
import { AppNavBar } from '../views/AppNavBar';

/**
 * 官方直播平台内嵌播放页。
 *
 * 只加载虎扑直播间给出的官方转播平台地址（如咪咕视频免费场次），
 * 视频由平台自己提供并鉴权，本应用不转存、不代理、不解析播放地址。
 */
@Component
export struct LiveWebPage {
  /** 参数格式："url||title" */
  param: string = '';
  @State url: string = '';
  @State title: string = '直播';
  @State progress: number = 0;
  /** 主文档加载失败提示（避免白屏无反馈） */
  @State loadError: string = '';
  private controller: web_webview.WebviewController = new web_webview.WebviewController();

  aboutToAppear(): void {
    const parts: string[] = this.param.split('||');
    if (parts.length >= 1) {
      this.url = parts[0];
    }
    if (parts.length >= 2 && parts[1].length > 0) {
      this.title = parts[1];
    }
    // 排查第三方 H5 在 ArkWeb 内的播放问题：允许通过 hdc fport + DevTools 远程调试
    try {
      web_webview.WebviewController.setWebDebuggingAccess(true);
    } catch (e) {
    }
  }

  /** 页面加载完成后打印环境探针（供真机 hilog 排查 WebView 兼容性） */
  private probePage(): void {
    const script: string =
      `(function(){try{var ms=(typeof MediaSource!=='undefined');return JSON.stringify({` +
      `online:navigator.onLine,ua:navigator.userAgent,ms:ms,` +
      `h264:ms&&MediaSource.isTypeSupported('video/mp4; codecs="avc1.42E01E,mp4a.40.2"'),` +
      `vid:document.querySelectorAll('video').length,title:document.title,href:location.href});` +
      `}catch(e){return 'probeerr:'+e;}})()`;
    this.controller.runJavaScript(script).then((r: string) => {
      hilog.info(0x0000, 'LiveWebProbe', '%{public}s', r);
    }).catch((e: Error) => {
      hilog.error(0x0000, 'LiveWebProbe', 'probe fail %{public}s', e.message);
    });
  }

  build() {
    NavDestination() {
      Column() {
        AppNavBar({ title: this.title })
        if (this.progress > 0 && this.progress < 100) {
          Progress({ value: this.progress, total: 100, type: ProgressType.Linear })
            .width('100%')
            .height(2)
            .color($r('app.color.brand_primary'))
        }
        if (this.loadError.length > 0) {
          Row({ space: 8 }) {
            Text(this.loadError)
              .fontSize(12)
              .fontColor($r('app.color.text_secondary'))
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
            Text('重试')
              .fontSize(12)
              .fontColor($r('app.color.brand_primary'))
              .padding({ left: 10, right: 10, top: 4, bottom: 4 })
              .onClick(() => {
                this.loadError = '';
                this.controller.loadUrl(this.url);
              })
          }
          .width('100%')
          .padding({ left: Spacing.lg, right: Spacing.lg, top: 8, bottom: 8 })
          .backgroundColor($r('app.color.tag_bg'))
          .alignItems(VerticalAlign.Center)
        }
        Web({ src: this.url, controller: this.controller })
          .width('100%')
          .layoutWeight(1)
          .domStorageAccess(true)
          .javaScriptAccess(true)
          // 不要求用户手势即可自动播放（否则第三方直播的视频会被卡在首帧）
          .mediaPlayGestureAccess(false)
          .mixedMode(MixedMode.All)
          .darkMode(WebDarkMode.Auto)
          .forceDarkAccess(false)
          // 飞球 H5 的 axios 拦截器会因 navigator.onLine=false 直接拦截全部请求（报"网络连接失败"），
          // 仅对 fqzb213.com 注入文档级脚本，保证该标志为 true（真正的网络失败仍由请求错误体现）
          .javaScriptOnDocumentStart([{
            script: `(function(){try{Object.defineProperty(navigator,'onLine',{get:function(){return true;},configurable:true});}catch(e){}})();`,
            scriptRules: ['https://*.fqzb213.com']
          }])
          .onProgressChange((e) => {
            this.progress = e.newProgress;
          })
          .onPageBegin(() => {
            this.loadError = '';
          })
          .onPageEnd(() => {
            this.probePage();
          })
          .onConsole((e) => {
            hilog.info(0x0000, 'LiveWebJs', '[%{public}d] %{public}s (%{public}s:%{public}d)',
              e.message.getMessageLevel(), e.message.getMessage(),
              e.message.getSourceId(), e.message.getLineNumber());
            return false;
          })
          .onErrorReceive((e) => {
            if (e.request.isMainFrame()) {
              const code: number = e.error.getErrorCode();
              const info: string = e.error.getErrorInfo();
              this.loadError = `页面加载失败（${code}）${info}`;
              hilog.error(0x0000, 'LiveWeb', 'main frame error %{public}d %{public}s url=%{public}s',
                code, info, e.request.getRequestUrl());
            }
          })
          .onHttpErrorReceive((e) => {
            if (e.request.isMainFrame()) {
              const code: number = e.response.getResponseCode();
              this.loadError = `页面返回 HTTP ${code}`;
              hilog.error(0x0000, 'LiveWeb', 'http error %{public}d url=%{public}s',
                code, e.request.getRequestUrl());
            }
          })
          .backgroundColor($r('app.color.bg_page'))
      }
      .width('100%')
      .height('100%')
      .padding({ bottom: Spacing.xs })
      .backgroundColor($r('app.color.bg_page'))
    }
    .hideTitleBar(true)
    .backgroundColor($r('app.color.bg_page'))
  }
}
