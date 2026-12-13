import AVFoundation
import AudioToolbox
import UIKit

/// Full-screen live camera that reads a product barcode and hands back its number.
final class BarcodeScannerViewController: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
    var onResult: ((String?) -> Void)?

    private let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "scanner.session")
    private var preview: AVCaptureVideoPreviewLayer?
    private var device: AVCaptureDevice?
    private var finished = false

    private let hint = UILabel()
    private let frameView = UIView()
    private let torchButton = UIButton(type: .system)

    override var prefersStatusBarHidden: Bool { true }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .portrait }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        buildOverlay()

        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            configure()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { ok in
                DispatchQueue.main.async { ok ? self.configure() : self.showDenied() }
            }
        default:
            showDenied()
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        preview?.frame = view.bounds
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        setTorch(false)
        sessionQueue.async { if self.session.isRunning { self.session.stopRunning() } }
    }

    // MARK: Camera

    private func configure() {
        guard let cam = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let input = try? AVCaptureDeviceInput(device: cam),
              session.canAddInput(input) else {
            hint.text = "Camera not available on this device."
            return
        }
        device = cam
        session.beginConfiguration()
        session.sessionPreset = .high
        session.addInput(input)

        let output = AVCaptureMetadataOutput()
        guard session.canAddOutput(output) else { session.commitConfiguration(); return }
        session.addOutput(output)
        output.setMetadataObjectsDelegate(self, queue: .main)
        let wanted: [AVMetadataObject.ObjectType] = [.ean13, .ean8, .upce, .code128, .code39, .code93, .itf14, .interleaved2of5, .qr]
        output.metadataObjectTypes = wanted.filter { output.availableMetadataObjectTypes.contains($0) }
        session.commitConfiguration()

        // Close-up focus helps small barcodes on cans and packets.
        if (try? cam.lockForConfiguration()) != nil {
            if cam.isFocusModeSupported(.continuousAutoFocus) { cam.focusMode = .continuousAutoFocus }
            if cam.isAutoFocusRangeRestrictionSupported { cam.autoFocusRangeRestriction = .near }
            cam.unlockForConfiguration()
        }
        torchButton.isHidden = !cam.hasTorch

        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspectFill
        layer.frame = view.bounds
        view.layer.insertSublayer(layer, at: 0)
        preview = layer

        sessionQueue.async {
            self.session.startRunning()
            DispatchQueue.main.async {
                // Only read barcodes inside the on-screen frame.
                output.rectOfInterest = layer.metadataOutputRectConverted(fromLayerRect: self.frameView.frame)
            }
        }
    }

    func metadataOutput(_ output: AVCaptureMetadataOutput,
                        didOutput objects: [AVMetadataObject],
                        from connection: AVCaptureConnection) {
        guard !finished,
              let code = objects.compactMap({ ($0 as? AVMetadataMachineReadableCodeObject)?.stringValue }).first,
              !code.isEmpty else { return }
        finished = true
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        AudioServicesPlaySystemSound(1057)
        frameView.layer.borderColor = UIColor.systemGreen.cgColor
        finish(normalise(code))
    }

    private func normalise(_ code: String) -> String { code.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func finish(_ code: String?) {
        sessionQueue.async { self.session.stopRunning() }
        dismiss(animated: true) { self.onResult?(code) }
    }

    private func setTorch(_ on: Bool) {
        guard let d = device, d.hasTorch, (try? d.lockForConfiguration()) != nil else { return }
        d.torchMode = on ? .on : .off
        d.unlockForConfiguration()
        torchButton.isSelected = on
    }

    private func showDenied() {
        hint.text = "Camera access is off. Turn it on in Settings › Wholesale › Camera."
        let settings = UIButton(type: .system)
        settings.setTitle("Open Settings", for: .normal)
        settings.titleLabel?.font = .systemFont(ofSize: 18, weight: .semibold)
        settings.tintColor = .white
        settings.translatesAutoresizingMaskIntoConstraints = false
        settings.addAction(UIAction { _ in
            if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
        }, for: .touchUpInside)
        view.addSubview(settings)
        NSLayoutConstraint.activate([
            settings.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            settings.topAnchor.constraint(equalTo: hint.bottomAnchor, constant: 16)
        ])
    }

    // MARK: Overlay

    private func buildOverlay() {
        frameView.layer.borderColor = UIColor.white.cgColor
        frameView.layer.borderWidth = 3
        frameView.layer.cornerRadius = 16
        frameView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(frameView)

        hint.text = "Point the camera at a barcode"
        hint.textColor = .white
        hint.font = .systemFont(ofSize: 17, weight: .medium)
        hint.textAlignment = .center
        hint.numberOfLines = 0
        hint.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(hint)

        let close = UIButton(type: .system)
        close.setTitle("Cancel", for: .normal)
        close.titleLabel?.font = .systemFont(ofSize: 18, weight: .semibold)
        close.tintColor = .white
        close.backgroundColor = UIColor.black.withAlphaComponent(0.5)
        close.layer.cornerRadius = 22
        close.contentEdgeInsets = UIEdgeInsets(top: 10, left: 22, bottom: 10, right: 22)
        close.translatesAutoresizingMaskIntoConstraints = false
        close.addAction(UIAction { [weak self] _ in self?.finish(nil) }, for: .touchUpInside)
        view.addSubview(close)

        torchButton.setImage(UIImage(systemName: "flashlight.off.fill"), for: .normal)
        torchButton.setImage(UIImage(systemName: "flashlight.on.fill"), for: .selected)
        torchButton.tintColor = .white
        torchButton.backgroundColor = UIColor.black.withAlphaComponent(0.5)
        torchButton.layer.cornerRadius = 28
        torchButton.accessibilityLabel = "Torch"
        torchButton.translatesAutoresizingMaskIntoConstraints = false
        torchButton.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.setTorch(!self.torchButton.isSelected)
        }, for: .touchUpInside)
        view.addSubview(torchButton)

        let g = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            frameView.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            frameView.centerYAnchor.constraint(equalTo: view.centerYAnchor, constant: -40),
            frameView.widthAnchor.constraint(equalTo: view.widthAnchor, multiplier: 0.82),
            frameView.heightAnchor.constraint(equalTo: frameView.widthAnchor, multiplier: 0.55),

            hint.topAnchor.constraint(equalTo: frameView.bottomAnchor, constant: 20),
            hint.leadingAnchor.constraint(equalTo: g.leadingAnchor, constant: 24),
            hint.trailingAnchor.constraint(equalTo: g.trailingAnchor, constant: -24),

            close.bottomAnchor.constraint(equalTo: g.bottomAnchor, constant: -24),
            close.centerXAnchor.constraint(equalTo: view.centerXAnchor),

            torchButton.topAnchor.constraint(equalTo: g.topAnchor, constant: 16),
            torchButton.trailingAnchor.constraint(equalTo: g.trailingAnchor, constant: -16),
            torchButton.widthAnchor.constraint(equalToConstant: 56),
            torchButton.heightAnchor.constraint(equalToConstant: 56)
        ])
    }
}
