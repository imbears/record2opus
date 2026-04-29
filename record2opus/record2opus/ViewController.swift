//
//  WebSocketViewController.swift
//  demo_av
//
//  Created by imbears on 2026/4/21.
//

import UIKit
import SnapKit
import AVFoundation
import record_ios


class ViewController: UIViewController {
    
    lazy var connect: UIButton = {
        let _btn: UIButton = .init(type: .custom)
        _btn.setTitle(" 连接 ", for: .normal)
        _btn.backgroundColor = .blue
        _btn.addTarget(self, action: #selector(Self.buttonActionHandler(_:)), for: .touchUpInside)
        return _btn
    }()
    
    lazy var disconnect: UIButton = {
        let _btn: UIButton = .init(type: .custom)
        _btn.setTitle(" 断开连接 ", for: .normal)
        _btn.backgroundColor = .red
        _btn.addTarget(self, action: #selector(Self.buttonActionHandler(_:)), for: .touchUpInside)
        return _btn
    }()
    
    lazy var textView: UITextView = {
        let _view: UITextView = .init()
        _view.isEditable = false
        _view.backgroundColor = .lightGray
        return _view
    }()
    
    lazy var start: UIButton = {
        let _btn: UIButton = .init(type: .custom)
        _btn.setTitle(" 录音 ", for: .normal)
        _btn.backgroundColor = .green
        _btn.addTarget(self, action: #selector(Self.buttonActionHandler(_:)), for: .touchUpInside)
        return _btn
        
    }()
    
    lazy var stopbtn: UIButton = {
        let _btn: UIButton = .init(type: .custom)
        _btn.setTitle(" 停止录音 ", for: .normal)
        _btn.backgroundColor = .red
        _btn.addTarget(self, action: #selector(Self.buttonActionHandler(_:)), for: .touchUpInside)
        return _btn
    }()
    
    
    var recorder: Recorder?
    var converter: OpusConverter?
    
    private var sessionId = ""
    
    var filedata = Data()
    
    override func viewDidLoad() {
        super.viewDidLoad()
        
        view.backgroundColor = .white
        
        view.addSubview(connect)
        connect.snp.makeConstraints {
            $0.top.equalTo(view.safeAreaLayoutGuide).offset(20)
            $0.left.equalToSuperview().offset(10)
            $0.width.greaterThanOrEqualTo(80)
            $0.height.equalTo(44)
        }
        
        view.addSubview(disconnect)
        disconnect.snp.makeConstraints {
            $0.top.equalTo(view.safeAreaLayoutGuide).offset(20)
            $0.left.equalTo(connect.snp.right).offset(10)
            $0.height.equalTo(44)
        }
        
        view.addSubview(start)
        start.snp.makeConstraints {
            $0.top.equalTo(view.safeAreaLayoutGuide).offset(20)
            $0.left.equalTo(disconnect.snp.right).offset(10)
            $0.width.greaterThanOrEqualTo(80)
            $0.height.equalTo(44)
        }
        
        view.addSubview(stopbtn)
        stopbtn.snp.makeConstraints {
            $0.top.equalTo(view.safeAreaLayoutGuide).offset(20)
            $0.left.equalTo(start.snp.right).offset(10)
            $0.height.equalTo(44)
        }
        
        view.addSubview(textView)
        textView.snp.makeConstraints {
            $0.top.equalTo(start.snp.bottom).offset(20)
            $0.left.right.bottom.equalTo(view.safeAreaLayoutGuide)
        }
        
    }
    
    @objc func buttonActionHandler(_ sender: UIButton) {
        switch sender {
        case connect:
            WebSocketClient.shared.connect(.init(string: "ws://ws.服务器.net/")!)
            WebSocketClient.shared.delegate = self
            
        case disconnect:
            WebSocketClient.shared.disconnect()
            
        case start:
            if AVAudioApplication.shared.recordPermission == .granted {
                record()
            } else if AVAudioApplication.shared.recordPermission == .undetermined {
                Task {
                    await AVAudioApplication.requestRecordPermission()
                    if AVAudioApplication.shared.recordPermission == .granted {
                        record()
                    } else {
                        textView.text += "麦克风 => 没权限"
                        textView.text += "\n"
                    }
                }
            } else {
                textView.text += "麦克风 => 没权限"
                textView.text += "\n"
            }
        case stopbtn:
            
            recorder?.stop { path in
                
            }
            
            WebSocketClient.shared.sendMessage(.string("{\"session_id\":\"\(sessionId)\",\"type\":\"listen\",\"mode\":\"manual\",\"state\":\"stop\"}")) { error in
                print("error => ", #line, error ?? "")
            }
            
        default:
            break
        }
    }
    
    private func record() {
        do {
            converter = .init()
            
            recorder = Recorder(stateEventHandler: { state in
                print(state)
            }, recordEventHandler: { data in
                guard let datas = try? self.converter?.encode(pcmData: data, sampleRate: 16000, channels: 1) else { return }
                datas.forEach { d in
                    
                    WebSocketClient.shared.sendMessage(.data(d)) { error in
                        print("error => ", #line, error ?? "")
                    }
                }
            })
            
            
            WebSocketClient.shared.sendMessage(.string("{\"session_id\":\"\(sessionId)\",\"type\":\"listen\",\"mode\":\"manual\",\"state\":\"start\"}")) { error in
                print("error => ", #line, error ?? "")
            }

            let iosconfig: IosConfig = .init(map: [:])
            let config: RecordConfig = .init(encoder: AudioEncoder.pcm16bits.rawValue, bitRate: 16000, sampleRate: 16000, numChannels: 1, iosConfig: iosconfig, streamBufferSize: 1024)
            try recorder?.startStream(config: config)
            
        } catch {
        }
        
    }
    
    deinit {
        recorder?.stop { path in
            
        }
        recorder = nil
        WebSocketClient.shared.disconnect()
    }
}

extension ViewController: WebSocketClientDelegate {
    func didReceive(_ result: Result<URLSessionWebSocketTask.Message, any Error>) {
        switch result {
        case .success(let success):
            switch success {
            case .data(let data):
                print("++++++++++++++++")
                
            case .string(let text):
                print("string =>", text)
                DispatchQueue.main.async { [unowned self] in
                    
                    textView.text += "+++++++++++++收到数据++++++++++++\n"
                    textView.text += text
                    textView.text += "\n"
                    
                    do {
                        let data = text.data(using: .utf8)!
                        let session = try JSONDecoder().decode(Session.self, from: data)
                        sessionId = session.session_id
                    } catch {
                    }
                }
            @unknown default:
                break
            }
        case .failure(let failure):
            print(failure)
        }
    }
}

extension ViewController: AVAudioRecorderDelegate {
    func audioRecorderEncodeErrorDidOccur(_ recorder: AVAudioRecorder, error: (any Error)?) {
        
    }
    func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        
    }
}



