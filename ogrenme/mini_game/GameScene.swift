//
//  GameScene.swift
//  ogrenme
//
//  Created by Ozan Aktaş on 14.09.2025.
//

import SpriteKit

final class GameScene: SKScene, SKPhysicsContactDelegate {
    // Fizik kategorileri
    struct Cat {
        static let ball: UInt32   = 1 << 0
        static let paddle: UInt32 = 1 << 1
        static let edge: UInt32   = 1 << 2
        static let target: UInt32 = 1 << 3
        static let bottom: UInt32 = 1 << 4
    }
    
    private weak var state: GameState?
    private var ball: SKShapeNode!
    private var paddle: SKSpriteNode!
    private var bottomSensor: SKNode!
    private var lastSpawnTime: TimeInterval = 0
    private let targetSpawnInterval: TimeInterval = 3.0
    private let paddleWidth: CGFloat = 90
    private let paddleHeight: CGFloat = 22   // daha kalın paddle
    private let ballRadius: CGFloat = 14     // daha büyük top
    private var logoNode: SKSpriteNode!
    
    private var ballScale: CGFloat = 1.0
    private var speedMultiplier: CGFloat = 1.0
    private var hazardExtraLifetime: TimeInterval = 0.0
    
    private var gameIsRunning = true
    private var startTime: TimeInterval = 0
    
    init(size: CGSize, state: GameState) {
        self.state = state
        super.init(size: size)
        NotificationCenter.default.addObserver(self, selector: #selector(restart), name: .arkhausMiniGameRestart, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(applyConfig(_:)), name: .arkhausMiniGameConfig, object: nil)
    }
    
    required init?(coder aDecoder: NSCoder) {
        super.init(coder: aDecoder)
    }
    
    deinit {
        NotificationCenter.default.removeObserver(self)
    }
    
    // Logo'yu ekle veya mevcutsa boyutunu sahneye göre güncelle (aspect-fill)
    private func addOrUpdateLogo() {
        let imageName = "arkhausLogo" // Assets.xcassets içindeki isim
        let node: SKSpriteNode
        if let existing = logoNode, existing.parent != nil {
            node = existing
        } else if let existingByName = childNode(withName: "bgLogo") as? SKSpriteNode {
            logoNode = existingByName
            node = existingByName
        } else {
            node = SKSpriteNode(imageNamed: imageName)
            node.name = "bgLogo"
            node.zPosition = -20
            addChild(node)
            logoNode = node
        }
        node.position = CGPoint(x: frame.midX, y: frame.midY)
        if let tex = node.texture {
            let texSize = tex.size()
            guard texSize.width > 0 && texSize.height > 0 else { return }
            let scale = max(size.width / texSize.width, size.height / texSize.height) * 0.85
            node.size = CGSize(width: texSize.width * scale, height: texSize.height * scale)
        } else {
            node.size = size
        }
    }
    
    override func didMove(to view: SKView) {
        // Artık beyaz arka plan yerine logo resmi olacak
        backgroundColor = .white
        backgroundColor = .white
        addOrUpdateLogo()
        
        physicsWorld.gravity = .zero
        physicsWorld.contactDelegate = self
        // Kenar çerçevesi: ekran sınırları = duvar
        
        // Kenar çerçevesi
        physicsBody = SKPhysicsBody(edgeLoopFrom: frame)
        physicsBody?.categoryBitMask = Cat.edge
        physicsBody?.contactTestBitMask = Cat.ball
        
        addPaddle()
        addBall()
        addBottomSensor()
        
        // İlk hız
        kickBallRandomly()
        startTime = 0
    }
    
    @objc private func restart() {
        removeAllChildren()
        ball = nil
        paddle = nil
        bottomSensor = nil
        removeAllActions()
        physicsWorld.speed = 1.0
        gameIsRunning = true
        startTime = 0
        backgroundColor = .white
        addOrUpdateLogo()
        state?.isGameOver = false
        state?.score = 0
        
        // Kenar çerçevesi geri ekle
        physicsBody = SKPhysicsBody(edgeLoopFrom: frame)
        physicsBody?.categoryBitMask = Cat.edge
        physicsBody?.contactTestBitMask = Cat.ball
        
        addPaddle()
        addBall()
        addBottomSensor()
        kickBallRandomly()
    }
    
    @objc private func applyConfig(_ note: Notification) {
        let ui = note.userInfo ?? [:]
        if let scale = ui["ballScale"] as? CGFloat { ballScale = scale }
        if let spd   = ui["speedMultiplier"] as? CGFloat { speedMultiplier = spd }
        if let extra = ui["hazardExtraLifetime"] as? TimeInterval { hazardExtraLifetime = extra }

        // topun boyutunu uygula
        if let ballNode = ball {
            ballNode.xScale = ballScale
            ballNode.yScale = ballScale
        }
    }
    
    private func addPaddle() {
        if let existing = childNode(withName: "paddle") { existing.removeFromParent() }
        paddle = SKSpriteNode(color: .black, size: CGSize(width: paddleWidth, height: paddleHeight))
        paddle.position = CGPoint(x: frame.midX, y: 40 + paddleHeight/2)
        paddle.name = "paddle"
        paddle.zPosition = 5
        paddle.physicsBody = SKPhysicsBody(rectangleOf: paddle.size)
        paddle.physicsBody?.isDynamic = false
        paddle.physicsBody?.categoryBitMask = Cat.paddle
        paddle.physicsBody?.contactTestBitMask = Cat.ball
        paddle.physicsBody?.collisionBitMask = Cat.ball
        addChild(paddle)
    }
    
    private func addBall() {
        if let existing = childNode(withName: "ball") { existing.removeFromParent() }
        ball = SKShapeNode(circleOfRadius: ballRadius)
        ball.fillColor = .systemBlue
        ball.strokeColor = .black
        ball.lineWidth = 1.5
        ball.position = CGPoint(x: frame.midX, y: frame.midY)
        ball.name = "ball"
        ball.zPosition = 4
        ball.physicsBody = SKPhysicsBody(circleOfRadius: ballRadius)
        ball.physicsBody?.allowsRotation = false
        ball.physicsBody?.restitution = 1.0
        ball.physicsBody?.friction = 0.0
        ball.physicsBody?.linearDamping = 0.0
        ball.physicsBody?.categoryBitMask = Cat.ball
        ball.physicsBody?.contactTestBitMask = Cat.paddle | Cat.edge | Cat.target | Cat.bottom
        ball.physicsBody?.collisionBitMask = Cat.paddle | Cat.edge | Cat.target
        addChild(ball)
        ball.xScale = ballScale
        ball.yScale = ballScale
    }
    
    private func addBottomSensor() {
        bottomSensor = SKNode()
        bottomSensor.position = CGPoint(x: frame.midX, y: -10) // çerçevenin biraz altı
        bottomSensor.physicsBody = SKPhysicsBody(edgeFrom: CGPoint(x: -frame.width/2, y: 0),
                                                 to: CGPoint(x:  frame.width/2, y: 0))
        bottomSensor.physicsBody?.categoryBitMask = Cat.bottom
        bottomSensor.physicsBody?.contactTestBitMask = Cat.ball
        bottomSensor.physicsBody?.collisionBitMask = 0
        addChild(bottomSensor)
    }
    
    private func kickBallRandomly() {
        // başlangıçta çok daha hızlı
        let dxBase: CGFloat = Bool.random() ? 450 : -450
        let dyBase: CGFloat = 620
        ball.physicsBody?.velocity = .zero
        ball.physicsBody?.applyImpulse(CGVector(dx: dxBase * speedMultiplier, dy: dyBase * speedMultiplier))
    }
    
    // Hedef (bonus) ekle: top çarparsa +5
    private func spawnTarget() {
        // Ekranın ortalarında rastgele bir nokta ama paddle’dan uzak
        if childNode(withName: "target") != nil { return }
        let margin: CGFloat = 30
        let randomX = CGFloat.random(in: (margin)...(size.width - margin))
        let randomY = CGFloat.random(in: (size.height * 0.35)...(size.height - margin))
        
        let target = SKShapeNode(circleOfRadius: 12)
        target.fillColor = .systemPink
        target.strokeColor = .black
        target.position = CGPoint(x: randomX, y: randomY)
        target.name = "target"
        target.zPosition = 1
        
        let body = SKPhysicsBody(circleOfRadius: 12)
        body.isDynamic = false
        body.categoryBitMask = Cat.target
        body.contactTestBitMask = Cat.ball
        body.collisionBitMask = 0
        target.physicsBody = body
        
        addChild(target)
        
        // Bir süre sonra yok olsun (vurulmazsa)
        let life: TimeInterval = 5.0 + hazardExtraLifetime
        target.run(.sequence([.wait(forDuration: life), .fadeOut(withDuration: 0.2), .removeFromParent()]))
    }
    
    // Dokunma/drag ile paddle’ı sağa-sola sürükleme
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard gameIsRunning, let t = touches.first else { return }
        let location = t.location(in: self)
        let clampedX = max(paddleWidth/2, min(size.width - paddleWidth/2, location.x))
        paddle.position.x = clampedX
    }
    
    // İlk dokunuşta paddle’ı taşıyabilmek için
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        touchesMoved(touches, with: event)
    }
    
    // Çarpışmalar
    func didBegin(_ contact: SKPhysicsContact) {
        let a = contact.bodyA.categoryBitMask
        let b = contact.bodyB.categoryBitMask
        let pair = a | b
        
        if pair == (Cat.ball | Cat.paddle) {
            // Paddle’a her temas +1
            state?.score += 1
            
            // Küçük bir açı varyasyonu ekle (oyun hissi)
            if let body = ball.physicsBody {
                // Topu yukarı yolla ve aşırı yatay açıyı engelle
                let speed = max(hypot(body.velocity.dx, body.velocity.dy), 1)
                // İzin verilen maksimum yatay oran (açı clamp)
                let maxHorizRatio: CGFloat = 0.55  // |dx| en fazla hızın %55'i
                let minHorizRatio: CGFloat = 0.18  // tamamen dik olmasın
                
                var newDx = body.velocity.dx
                // İşaretini koruyarak mutlak değeri kıstır
                let sign: CGFloat = newDx >= 0 ? 1 : -1
                let absDx = min(max(abs(newDx), speed * minHorizRatio), speed * maxHorizRatio)
                newDx = absDx * sign
                let newDy = sqrt(max(speed * speed - newDx * newDx, 1))
                
                body.velocity = CGVector(dx: newDx, dy: abs(newDy)) // yukarı
            }
        }
        
        if pair == (Cat.ball | Cat.target) {
            // Bonus hedefe değince +5 ve hedefi kaldır
            state?.score += 5
            
            if let node = (contact.bodyA.categoryBitMask == Cat.target ? contact.bodyA.node : contact.bodyB.node) {
                node.run(.sequence([.scale(to: 0.5, duration: 0.08), .removeFromParent()]))
            }
            
            // Hedefe çarptıktan sonra da yatayda takılmayı azalt: açıyı kısıtla ve hafif merkez itişi ver
            if let body = ball.physicsBody {
                let currentV = body.velocity
                let speed = max(hypot(currentV.dx, currentV.dy), 240) // minimum hız tabanı
                let maxHorizRatio: CGFloat = 0.50  // |dx| hızın en fazla %50'si
                let minHorizRatio: CGFloat = 0.20  // tamamen dik olmasın
                
                // İmza koruyarak |dx| aralığını kıstır
                let sign: CGFloat = currentV.dx >= 0 ? 1 : -1
                let absDx = min(max(abs(currentV.dx), speed * minHorizRatio), speed * maxHorizRatio)
                let newDx = absDx * sign
                var newDy = sqrt(max(speed * speed - newDx * newDx, 1))
                
                // Mevcut dikey yönü koru (yukarı gidiyorsa yukarı, aşağı gidiyorsa aşağı)
                if currentV.dy < 0 { newDy = -newDy }
                
                // Hafif merkez bias'ı: top sahne ortasına doğru çok küçük bir itiş alsın
                let centerBias: CGFloat = (size.width * 0.5 - ball.position.x) * 0.02
                body.velocity = CGVector(dx: newDx + centerBias, dy: newDy)
            }
        }
        
        if pair == (Cat.ball | Cat.bottom) {
            // Oyun bitti
            gameOver()
        }
        
        // Alt kenar (edge loop) ile temas da ölüm olsun
        if pair == (Cat.ball | Cat.edge) {
            let y = contact.contactPoint.y
            if y <= ballRadius + 0.5 { // alt sınır
                gameOver()
            }
        }
    }
    
    private func gameOver() {
        guard gameIsRunning else { return }
        gameIsRunning = false
        physicsWorld.speed = 0.0
        state?.isGameOver = true
    }
    
    override func update(_ currentTime: TimeInterval) {
        guard gameIsRunning else { return }
        
        // Başlangıç zamanını ayarla (ilk frame)
        if startTime == 0 { startTime = currentTime }
        let elapsed = currentTime - startTime
        // Zamanla artan hız hedefleri (çok daha hızlı!)
        let baseMin: CGFloat = 650   // başlangıç hedef hız çok daha yüksek
        let baseMax: CGFloat = 900
        let incMin  = min(CGFloat(elapsed) * 35, 450)  // çok daha hızlı artış
        let incMax  = min(CGFloat(elapsed) * 42, 550)
        let targetMin = baseMin + incMin
        let targetMax = baseMax + incMax
        
        
        if let body = ball.physicsBody {
            let speed = hypot(body.velocity.dx, body.velocity.dy)
            if speed < targetMin {
                let scale = targetMin / max(speed, 1)
                body.velocity = CGVector(dx: body.velocity.dx * scale, dy: body.velocity.dy * scale)
            } else if speed > targetMax {
                let scale = targetMax / speed
                body.velocity = CGVector(dx: body.velocity.dx * scale, dy: body.velocity.dy * scale)
            }
            // Alt kaçırma: sensor teması ıskalarsa Y konumundan yakala
            if ball.position.y <= ballRadius + 0.5, body.velocity.dy < 0 {
                gameOver()
            }
        }
        
        // Belirli aralıklarla hedef oluştur
        if currentTime - lastSpawnTime > targetSpawnInterval {
            lastSpawnTime = currentTime
            // Ekranda zaten hedef yoksa ekle (kalabalığı önlemek için)
            if childNode(withName: "target") == nil {
                spawnTarget()
            }
        }
    }
    
    // Ekran boyutu değişince fizik kenarlarını güncelle
    func resize(to newSize: CGSize) {
        guard newSize.width > 0 && newSize.height > 0 else { return }
        self.size = newSize
        self.physicsBody = SKPhysicsBody(edgeLoopFrom: CGRect(origin: .zero, size: newSize))
        self.physicsBody?.categoryBitMask = Cat.edge
        self.physicsBody?.contactTestBitMask = Cat.ball
        // Bottom sensörü yeniden kur
        bottomSensor?.removeFromParent()
        addBottomSensor()
        addOrUpdateLogo()
    }
}
