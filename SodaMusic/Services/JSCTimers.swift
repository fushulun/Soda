//
//  JSCTimers.swift
//  给 JavaScriptCore 补上 setTimeout / clearTimeout / setInterval / clearInterval
//
//  背景：JSCore 是个裸引擎，没有浏览器的宿主环境，这些计时器不存在。
//  音源脚本普遍用 setTimeout 做超时竞速（`withTimeout(promise, ms)`），
//  缺了它整条取链逻辑会在 1ms 内全部失败，报 "Can't find variable: setTimeout"。
//

import Foundation
import JavaScriptCore

final class JSCTimerHub {

    private unowned let context: JSContext
    private var workItems: [Int: DispatchWorkItem] = [:]
    private var sources: [Int: DispatchSourceTimer] = [:]
    private var nextID = 1
    private let lock = NSLock()

    init(context: JSContext) {
        self.context = context
    }

    /// 挂到 context 上；需要调用方强引用这个对象，否则计时器会失效
    func install() {
        let hub = self

        let setTimeoutBlock: @convention(block) (JSValue, JSValue) -> JSValue = { fn, delay in
            hub.schedule(runOnce: fn, milliseconds: delay.toDouble())
        }
        context.setObject(setTimeoutBlock, forKeyedSubscript: "setTimeout" as NSString)

        let setIntervalBlock: @convention(block) (JSValue, JSValue) -> JSValue = { fn, delay in
            hub.scheduleRepeating(fn, milliseconds: delay.toDouble())
        }
        context.setObject(setIntervalBlock, forKeyedSubscript: "setInterval" as NSString)

        let clearBlock: @convention(block) (JSValue) -> Void = { token in
            hub.cancel(token.toInt32())
        }
        context.setObject(clearBlock, forKeyedSubscript: "clearTimeout" as NSString)
        context.setObject(clearBlock, forKeyedSubscript: "clearInterval" as NSString)

        // 有些脚本会顺手用，给了不亏
        let btoaBlock: @convention(block) (String) -> String = { text in
            Data(text.utf8).base64EncodedString()
        }
        let atobBlock: @convention(block) (String) -> String = { base64 in
            guard let data = Data(base64Encoded: base64, options: [.ignoreUnknownCharacters]) else { return "" }
            return String(data: data, encoding: .utf8) ?? ""
        }
        context.setObject(btoaBlock, forKeyedSubscript: "btoa" as NSString)
        context.setObject(atobBlock, forKeyedSubscript: "atob" as NSString)
    }

    // MARK: - 实现

    private func schedule(runOnce fn: JSValue, milliseconds: Double) -> JSValue {
        lock.lock()
        let id = nextID
        nextID += 1
        lock.unlock()

        let delay = max(0, milliseconds) / 1000.0
        let item = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.lock.lock()
            self.workItems.removeValue(forKey: id)
            self.lock.unlock()
            // JS 调用统一回主线程，避免跨线程碰同一个 context
            DispatchQueue.main.async {
                _ = fn.call(withArguments: [])
            }
        }

        lock.lock()
        workItems[id] = item
        lock.unlock()

        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
        return JSValue(newNumber: Double(id), in: context)
    }

    private func scheduleRepeating(_ fn: JSValue, milliseconds: Double) -> JSValue {
        lock.lock()
        let id = nextID
        nextID += 1
        lock.unlock()

        let interval = max(0.01, milliseconds / 1000.0)
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now() + interval, repeating: interval)
        timer.setEventHandler {
            _ = fn.call(withArguments: [])
        }
        timer.resume()

        lock.lock()
        sources[id] = timer
        lock.unlock()

        return JSValue(newNumber: Double(id), in: context)
    }

    func cancel(_ id: Int32) {
        let key = Int(id)

        lock.lock()
        let item = workItems.removeValue(forKey: key)
        let timer = sources.removeValue(forKey: key)
        lock.unlock()

        item?.cancel()
        timer?.cancel()
    }

    /// 换歌/重载时清掉挂着的计时器
    func cancelAll() {
        lock.lock()
        let items = workItems.values
        let timers = sources.values
        workItems.removeAll()
        sources.removeAll()
        lock.unlock()

        items.forEach { $0.cancel() }
        timers.forEach { $0.cancel() }
    }

    deinit {
        cancelAll()
    }
}
