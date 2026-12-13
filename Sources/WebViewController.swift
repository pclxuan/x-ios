import UIKit
import WebKit
import PhotosUI
import Photos
import AudioToolbox

let XAppURL = "http://43.249.192.147:8080"

class WebViewController: UIViewController, WKNavigationDelegate, WKScriptMessageHandler, PHPickerViewControllerDelegate {

    var webView: WKWebView!
    var loadingView: UIView!
    var spinner: UIActivityIndicatorView!

    override func viewDidLoad() {
        super.viewDidLoad()

        let cfg = WKWebViewConfiguration()
        cfg.allowsInlineMediaPlayback = true
        cfg.mediaTypesRequiringUserActionForPlayback = []
        if #available(iOS 14.0, *) {
            cfg.defaultWebpagePreferences.allowsContentJavaScript = true
        }
        cfg.userContentController.add(self, name: "xbridge")
        cfg.userContentController.addUserScript(WKUserScript(source: XBridgeJS,
                                                            injectionTime: .atDocumentStart,
                                                            forMainFrameOnly: false))

        webView = WKWebView(frame: view.bounds, configuration: cfg)
        webView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        webView.navigationDelegate = self
        webView.scrollView.bounces = false
        webView.isOpaque = false
        webView.backgroundColor = UIColor(red: 0.039, green: 0.043, blue: 0.059, alpha: 1)
        webView.scrollView.backgroundColor = webView.backgroundColor
        if #available(iOS 15.0, *) {
            webView.underPageBackgroundColor = webView.backgroundColor
        }
        webView.allowsBackForwardNavigationGestures = true
        view.addSubview(webView)

        loadingView = UIView(frame: view.bounds)
        loadingView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        loadingView.backgroundColor = webView.backgroundColor
        spinner = UIActivityIndicatorView(style: .large)
        spinner.color = .white
        spinner.center = loadingView.center
        spinner.autoresizingMask = [.flexibleTopMargin, .flexibleBottomMargin, .flexibleLeftMargin, .flexibleRightMargin]
        loadingView.addSubview(spinner)
        spinner.startAnimating()
        view.addSubview(loadingView)

        load()
    }

    func load() {
        guard let url = URL(string: XAppURL) else { return }
        var req = URLRequest(url: url)
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.timeoutInterval = 20
        webView.load(req)
    }

    override var preferredStatusBarStyle: UIStatusBarStyle {
        return .lightContent
    }

    // MARK: - Web navigation

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        hideLoading()
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        showOffline()
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        showOffline()
    }

    func hideLoading() {
        UIView.animate(withDuration: 0.2, animations: {
            self.loadingView.alpha = 0
        }, completion: { _ in
            self.loadingView.isHidden = true
            self.spinner.stopAnimating()
        })
    }

    func showOffline() {
        let alert = UIAlertController(title: "连接失败", message: "无法连接到服务器，请检查网络后重试。", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "重试", style: .default, handler: { _ in
            self.load()
        }))
        present(alert, animated: true)
    }

    // MARK: - JS bridge

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any], let action = body["action"] as? String else { return }
        let url = (body["url"] as? String) ?? ""
        let text = (body["text"] as? String) ?? ""

        switch action {
        case "toast":
            toast(text)
        case "vibrate":
            AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
            let gen = UIImpactFeedbackGenerator(style: .light)
            gen.impactOccurred()
        case "openImage":
            fetchImage(url) { img in
                if let img = img {
                    let vc = ImageViewerController(image: img, remoteURL: url)
                    vc.modalPresentationStyle = .fullScreen
                    vc.modalTransitionStyle = .crossDissolve
                    self.present(vc, animated: true)
                }
            }
        case "saveImage":
            fetchImage(url) { img in
                if let img = img { self.saveToAlbum(img) }
            }
        case "pickImage":
            presentPicker()
        case "reload":
            load()
        default:
            break
        }
    }

    func toast(_ text: String) {
        let label = UILabel()
        label.text = text
        label.numberOfLines = 0
        label.textAlignment = .center
        label.textColor = .white
        label.font = UIFont.systemFont(ofSize: 14, weight: .medium)
        label.backgroundColor = UIColor(white: 0.1, alpha: 0.92)
        label.layer.cornerRadius = 12
        label.layer.masksToBounds = true
        let maxW = view.bounds.width - 80
        let size = label.sizeThatFits(CGSize(width: maxW, height: 400))
        let w = min(maxW, size.width + 32)
        let h = size.height + 24
        label.frame = CGRect(x: (view.bounds.width - w) / 2, y: view.bounds.height - h - 120, width: w, height: h)
        label.alpha = 0
        view.addSubview(label)
        UIView.animate(withDuration: 0.2, animations: { label.alpha = 1 }) { _ in
            UIView.animate(withDuration: 0.25, delay: 1.2, options: [], animations: {
                label.alpha = 0
            }, completion: { _ in label.removeFromSuperview() })
        }
    }

    func fetchImage(_ urlStr: String, completion: @escaping (UIImage?) -> Void) {
        if let d = Data(base64Encoded: urlStr) {
            completion(UIImage(data: d))
            return
        }
        guard let url = URL(string: urlStr) else {
            completion(nil)
            return
        }
        URLSession.shared.dataTask(with: url) { data, _, _ in
            let img = data.flatMap { UIImage(data: $0) }
            DispatchQueue.main.async { completion(img) }
        }.resume()
    }

    func saveToAlbum(_ image: UIImage) {
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            DispatchQueue.main.async {
                guard status == .authorized || status == .limited else {
                    self.toast("没有相册权限，请到设置里开启")
                    return
                }
                UIImageWriteToSavedPhotosAlbum(image, nil, nil, nil)
                self.toast("已保存到相册")
            }
        }
    }

    // MARK: - Photo picker

    func presentPicker() {
        if #available(iOS 14.0, *) {
            var cfg = PHPickerConfiguration(photoLibrary: .shared())
            cfg.filter = .images
            cfg.selectionLimit = 1
            let picker = PHPickerViewController(configuration: cfg)
            picker.delegate = self
            present(picker, animated: true)
        }
    }

    @available(iOS 14.0, *)
    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true)
        guard let item = results.first?.itemProvider, item.canLoadObject(ofClass: UIImage.self) else { return }
        item.loadObject(ofClass: UIImage.self) { obj, _ in
            guard let img = obj as? UIImage else { return }
            let maxSide: CGFloat = 1280
            let scale = min(1, maxSide / max(img.size.width, img.size.height))
            let newSize = CGSize(width: img.size.width * scale, height: img.size.height * scale)
            UIGraphicsBeginImageContextWithOptions(newSize, true, 1)
            img.draw(in: CGRect(origin: .zero, size: newSize))
            let small = UIGraphicsGetImageFromCurrentImageContext() ?? img
            UIGraphicsEndImageContext()
            guard let data = small.jpegData(compressionQuality: 0.82) else { return }
            let dataURL = "data:image/jpeg;base64," + data.base64EncodedString()
            DispatchQueue.main.async {
                let js = "window.onPickedImage && window.onPickedImage('" + dataURL + "');"
                self.webView.evaluateJavaScript(js, completionHandler: nil)
            }
        }
    }

    // MARK: - Forward navigation for H5 links that leave the app

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = navigationAction.request.url else {
            decisionHandler(.allow)
            return
        }
        let scheme = url.scheme?.lowercased() ?? ""
        if scheme == "tel" || scheme == "mailto" || scheme == "sms" {
            UIApplication.shared.open(url, options: [:], completionHandler: nil)
            decisionHandler(.cancel)
            return
        }
        decisionHandler(.allow)
    }
}

let XBridgeJS = """
(function(){
  if (window.XBridge) return;
  function call(o){ try { window.webkit.messageHandlers.xbridge.postMessage(o); } catch(e) {} }
  window.XBridge = {
    platform: 'ios',
    ping: function(){ return 'ios'; },
    toast: function(t){ call({action:'toast', text: String(t == null ? '' : t)}); },
    vibrate: function(){ call({action:'vibrate'}); },
    openImage: function(u){ call({action:'openImage', url: String(u == null ? '' : u)}); },
    saveImage: function(u){ call({action:'saveImage', url: String(u == null ? '' : u)}); },
    pickImage: function(){ call({action:'pickImage'}); },
    reload: function(){ call({action:'reload'}); }
  };
})();
"""