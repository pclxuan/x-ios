import UIKit
import Photos

class ImageViewerController: UIViewController, UIScrollViewDelegate {

    let image: UIImage
    let remoteURL: String

    var scrollView: UIScrollView!
    var imageView: UIImageView!
    var closeButton: UIButton!
    var bgAlpha: CGFloat = 1

    init(image: UIImage, remoteURL: String) {
        self.image = image
        self.remoteURL = remoteURL
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black

        scrollView = UIScrollView(frame: view.bounds)
        scrollView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        scrollView.delegate = self
        scrollView.minimumZoomScale = 1
        scrollView.maximumZoomScale = 5
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.bouncesZoom = true
        scrollView.contentInsetAdjustmentBehavior = .never
        view.addSubview(scrollView)

        imageView = UIImageView(image: image)
        imageView.contentMode = .scaleAspectFit
        imageView.frame = scrollView.bounds
        imageView.isUserInteractionEnabled = true
        scrollView.addSubview(imageView)
        scrollView.contentSize = scrollView.bounds.size

        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(onDoubleTap(_:)))
        doubleTap.numberOfTapsRequired = 2
        scrollView.addGestureRecognizer(doubleTap)

        let singleTap = UITapGestureRecognizer(target: self, action: #selector(onSingleTap))
        singleTap.numberOfTapsRequired = 1
        singleTap.require(toFail: doubleTap)
        scrollView.addGestureRecognizer(singleTap)

        let longPress = UILongPressGestureRecognizer(target: self, action: #selector(onLongPress(_:)))
        scrollView.addGestureRecognizer(longPress)

        let pan = UIPanGestureRecognizer(target: self, action: #selector(onPan(_:)))
        pan.delegate = self
        scrollView.addGestureRecognizer(pan)

        closeButton = UIButton(type: .system)
        closeButton.setTitle("✕", for: .normal)
        closeButton.setTitleColor(.white, for: .normal)
        closeButton.titleLabel?.font = UIFont.systemFont(ofSize: 26, weight: .regular)
        closeButton.frame = CGRect(x: 16, y: 52, width: 44, height: 44)
        closeButton.backgroundColor = UIColor(white: 1, alpha: 0.12)
        closeButton.layer.cornerRadius = 22
        closeButton.addTarget(self, action: #selector(close), for: .touchUpInside)
        view.addSubview(closeButton)
    }

    override var preferredStatusBarStyle: UIStatusBarStyle {
        return .lightContent
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? {
        return imageView
    }

    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        let offsetX = max((scrollView.bounds.width - scrollView.contentSize.width) / 2, 0)
        let offsetY = max((scrollView.bounds.height - scrollView.contentSize.height) / 2, 0)
        scrollView.contentInset = UIEdgeInsets(top: offsetY, left: offsetX, bottom: offsetY, right: offsetX)
    }

    @objc func onDoubleTap(_ g: UITapGestureRecognizer) {
        if scrollView.zoomScale > 1.01 {
            scrollView.setZoomScale(1, animated: true)
            return
        }
        let p = g.location(in: imageView)
        let w = scrollView.bounds.width / 2.5
        let h = scrollView.bounds.height / 2.5
        scrollView.zoom(to: CGRect(x: p.x - w / 2, y: p.y - h / 2, width: w, height: h), animated: true)
    }

    @objc func onSingleTap() {
        closeButton.isHidden = !closeButton.isHidden
    }

    @objc func onLongPress(_ g: UILongPressGestureRecognizer) {
        guard g.state == .began else { return }
        let sheet = UIAlertController(title: nil, message: nil, preferredStyle: .actionSheet)
        sheet.addAction(UIAlertAction(title: "保存到相册", style: .default, handler: { _ in
            PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
                DispatchQueue.main.async {
                    guard status == .authorized || status == .limited else { return }
                    UIImageWriteToSavedPhotosAlbum(self.image, nil, nil, nil)
                }
            }
        }))
        sheet.addAction(UIAlertAction(title: "取消", style: .cancel))
        if let pop = sheet.popoverPresentationController {
            pop.sourceView = view
            pop.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
        }
        present(sheet, animated: true)
    }

    @objc func onPan(_ g: UIPanGestureRecognizer) {
        guard scrollView.zoomScale <= 1.01 else { return }
        let t = g.translation(in: view)
        switch g.state {
        case .changed:
            imageView.center = CGPoint(x: view.bounds.midX + t.x, y: view.bounds.midY + t.y)
            let p = min(abs(t.y) / 300, 1)
            view.backgroundColor = UIColor(white: 0, alpha: 1 - p * 0.75)
        case .ended, .cancelled:
            if abs(t.y) > 160 {
                close()
            } else {
                UIView.animate(withDuration: 0.2) {
                    self.imageView.center = CGPoint(x: self.view.bounds.midX, y: self.view.bounds.midY)
                    self.view.backgroundColor = .black
                }
            }
        default:
            break
        }
    }

    @objc func close() {
        dismiss(animated: true)
    }
}

extension ImageViewerController: UIGestureRecognizerDelegate {
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        return true
    }
}