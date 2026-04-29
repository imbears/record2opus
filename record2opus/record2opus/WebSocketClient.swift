//
//  WebSocketClient.swift
//  demo_av
//
//  Created by imbears on 2026/4/21.
//

import Foundation

protocol WebSocketClientDelegate: AnyObject {
    func didReceive(_ result: Result<URLSessionWebSocketTask.Message, any Error>)
}

class WebSocketClient: NSObject {
    
    internal weak var delegate: WebSocketClientDelegate?
    
    internal static var shared: WebSocketClient = .init()
    
    internal var session: URLSession?
    
    private let safeQueue: DispatchQueue = .init(label: "WebSocketClient.sendMessage.queue")
    
    private var webSocketTask: URLSessionWebSocketTask?
    
    private var request: URLRequest?
    
    private let delegateQueue: OperationQueue = .init()
    
    private var isCancel: Bool = false
    
    private var callbackQueue: DispatchQueue!
    
    internal func connect(_ url: URL, callbackQueue: DispatchQueue = .init(label: "DispatchQueue.callbackQueue")) {
        self.callbackQueue = callbackQueue
        let configuration: URLSessionConfiguration = .default
        configuration.httpAdditionalHeaders = [
            "Device-Id": "02:14:63:26:1B:C8"
        ]
        let session: URLSession = .init(configuration: configuration, delegate: self, delegateQueue: delegateQueue)
        self.session = session
        let request: URLRequest = .init(url: url)
        self.request = request
        webSocketTask = session.webSocketTask(with: request)
        webSocketTask?.resume()
        receive()
        sendPing()
    }
    
    internal func disconnect() {
        isCancel = true
        webSocketTask?.cancel(with: .goingAway, reason: nil)
        webSocketTask = nil
    }
    
    internal func sendMessage(_ message: URLSessionWebSocketTask.Message, completionHandler handler: @escaping ((any Error)?) -> Void) {
        safeQueue.sync {
            if case URLSessionWebSocketTask.Message.string(let text) = message {
                print("++++++", text)
            }
            webSocketTask?.send(message, completionHandler: handler)
        }
    }
    
    private func sendPing() {
        guard isCancel == false else { return }
        webSocketTask?.sendPing { error in
            print("心跳检测 => ", error ?? "")
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) {
            self.sendPing()
        }
    }
    
    private func receive() {
        webSocketTask?.receive { [unowned self] result in
            callbackQueue.async {
                self.delegate?.didReceive(result)
            }
            receive()
        }
    }
}

extension WebSocketClient: URLSessionWebSocketDelegate {
    internal func urlSession(_ session: URLSession, webSocketTask: URLSessionWebSocketTask, didOpenWithProtocol protocol: String?) {
        print(#function, "webSocketTask connect")
        sendMessage(.string("{\"type\":\"hello\",\"transport\":\"websocket\",\"platform\":\"ios\",\"audio_params\":{\"format\":\"opus\",\"sample_rate\":16000,\"channels\":1,\"frame_duration\":60}}")) { error in
            print("connect => ", error ?? "")
        }
    }

    internal func urlSession(_ session: URLSession, webSocketTask: URLSessionWebSocketTask, didCloseWith closeCode: URLSessionWebSocketTask.CloseCode, reason: Data?) {
        if let reason = reason, let string = String(data: reason, encoding: .utf8) {
            print(string)
        } else {
            print("error", #function)
        }
    }
}
