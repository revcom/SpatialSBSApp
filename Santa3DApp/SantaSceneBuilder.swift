//
//  SantaSceneBuilder.swift
//  Santa3DApp
//
//  Created by Robert Crago on 15/12/2026.
//
import SceneKit
import UIKit
import Combine

@MainActor
final class SantaFlightController: ObservableObject {
    let scene = SCNScene()
    let leftCameraNode = SCNNode()
    let rightCameraNode = SCNNode()
    
    private let sleighRigNode = SCNNode()
    private var reindeerLegs: [SCNNode] = []
    private var sleighRunners: SCNNode?
    
    // Stereo & Flight Parameters
    var ipdBaseline: Float = 0.065 {
        didSet { updateCameraOffsets() }
    }
    var convergenceZ: Float = 0.0 {
        didSet { updateCameraOffsets() }
    }
    var maxPopOutZ: Float = 3.2
    
    // Flight duration in seconds
    let totalDuration: Double = 9.0
    
    init() {
        setupEnvironment()
        setupMountains()
        setupSnowParticles()
        buildSantaAndSleigh()
        setupStereoCameras()
        applyFlightState(progress: 0.0)
    }
    
    private func setupEnvironment() {
        scene.background.contents = UIColor(red: 0.03, green: 0.06, blue: 0.14, alpha: 1.0)
        scene.fogColor = UIColor(red: 0.05, green: 0.09, blue: 0.20, alpha: 1.0)
        scene.fogStartDistance = 12.0
        scene.fogEndDistance = 38.0
        
        // Moonlight directional light
        let moonLight = SCNLight()
        moonLight.type = .directional
        moonLight.color = UIColor(red: 0.85, green: 0.92, blue: 1.0, alpha: 1.0)
        moonLight.intensity = 1200
        moonLight.castsShadow = true
        let moonNode = SCNNode()
        moonNode.light = moonLight
        moonNode.eulerAngles = SCNVector3(-Float.pi / 3.5, Float.pi / 5, 0)
        scene.rootNode.addChildNode(moonNode)
        
        // Warm lantern glow following the sleigh
        let sleighLight = SCNLight()
        sleighLight.type = .omni
        sleighLight.color = UIColor(red: 1.0, green: 0.75, blue: 0.35, alpha: 1.0)
        sleighLight.intensity = 650
        sleighLight.attenuationEndDistance = 6.0
        let lightNode = SCNNode()
        lightNode.light = sleighLight
        lightNode.position = SCNVector3(0, 0.8, 0.4)
        sleighRigNode.addChildNode(lightNode)
        
        // Ambient fill
        let ambient = SCNLight()
        ambient.type = .ambient
        ambient.color = UIColor(red: 0.25, green: 0.32, blue: 0.48, alpha: 1.0)
        ambient.intensity = 450
        let ambientNode = SCNNode()
        ambientNode.light = ambient
        scene.rootNode.addChildNode(ambientNode)
    }
    
    private func setupMountains() {
        let mountainGroup = SCNNode()
        // Placed behind the Z=0 zero-parallax plane so mountains sit deep inside the 3D TV
        mountainGroup.position = SCNVector3(0, -2.6, -14.0)
        
        let snowMat = SCNMaterial()
        snowMat.diffuse.contents = UIColor(red: 0.92, green: 0.96, blue: 1.0, alpha: 1.0)
        snowMat.roughness.contents = 0.65
        
        let rockMat = SCNMaterial()
        rockMat.diffuse.contents = UIColor(red: 0.22, green: 0.27, blue: 0.36, alpha: 1.0)
        rockMat.roughness.contents = 0.85
        
        let peaks: [(x: Float, z: Float, r: Float, h: Float)] = [
            (-8.5, -4.0, 5.2, 8.5),
            (-3.2, -6.5, 6.0, 10.5),
            ( 2.8, -5.0, 5.8, 9.8),
            ( 8.2, -3.5, 5.0, 8.2),
            (-5.5, -1.0, 4.0, 6.2),
            ( 0.2, -1.5, 4.4, 6.8),
            ( 5.6, -0.8, 4.2, 6.4)
        ]
        
        for p in peaks {
            let baseCone = SCNCone(topRadius: 0.15, bottomRadius: CGFloat(p.r), height: CGFloat(p.h))
            baseCone.radialSegmentCount = 14
            baseCone.materials = [rockMat]
            let peakNode = SCNNode(geometry: baseCone)
            peakNode.position = SCNVector3(p.x, p.h / 2.0, p.z)
            
            // Snow cap
            let capHeight = p.h * 0.46
            let capBottomR = p.r * 0.46
            let snowCap = SCNCone(topRadius: 0.12, bottomRadius: CGFloat(capBottomR), height: CGFloat(capHeight))
            snowCap.radialSegmentCount = 14
            snowCap.materials = [snowMat]
            let capNode = SCNNode(geometry: snowCap)
            capNode.position = SCNVector3(0, (p.h - capHeight) / 2.0 + 0.02, 0)
            peakNode.addChildNode(capNode)
            
            mountainGroup.addChildNode(peakNode)
        }
        
        // Snowy valley floor
        let floorGeo = SCNBox(width: 45, height: 0.5, length: 35, chamferRadius: 0)
        floorGeo.materials = [snowMat]
        let floorNode = SCNNode(geometry: floorGeo)
        floorNode.position = SCNVector3(0, 0, -5)
        mountainGroup.addChildNode(floorNode)
        
        scene.rootNode.addChildNode(mountainGroup)
    }
    
    private func setupSnowParticles() {
        let snow = SCNParticleSystem()
        snow.birthRate = 220
        snow.particleLifeSpan = 8.0
        snow.emissionDuration = 1.0
        snow.loops = true
        snow.particleSize = 0.035
        snow.particleColor = UIColor.white.withAlphaComponent(0.85)
        snow.emitterShape = SCNBox(width: 18, height: 1, length: 18, chamferRadius: 0)
        snow.emittingDirection = SCNVector3(0.15, -1.0, 0.05)
        snow.particleVelocity = 1.6
        snow.particleVelocityVariation = 0.6
        snow.isAffectedByGravity = false
        
        let emitterNode = SCNNode()
        emitterNode.position = SCNVector3(0, 6.5, -2.0)
        emitterNode.addParticleSystem(snow)
        scene.rootNode.addChildNode(emitterNode)
    }
    
    private func buildSantaAndSleigh() {
        scene.rootNode.addChildNode(sleighRigNode)
        
        let redMat = SCNMaterial()
        redMat.diffuse.contents = UIColor(red: 0.82, green: 0.08, blue: 0.12, alpha: 1.0)
        redMat.metalness.contents = 0.25
        redMat.roughness.contents = 0.3
        
        let goldMat = SCNMaterial()
        goldMat.diffuse.contents = UIColor(red: 0.95, green: 0.78, blue: 0.25, alpha: 1.0)
        goldMat.metalness.contents = 0.85
        goldMat.roughness.contents = 0.2
        
        let whiteTrimMat = SCNMaterial()
        whiteTrimMat.diffuse.contents = UIColor.white
        whiteTrimMat.roughness.contents = 0.8
        
        let skinMat = SCNMaterial()
        skinMat.diffuse.contents = UIColor(red: 0.98, green: 0.80, blue: 0.70, alpha: 1.0)
        
        // Sleigh body (oriented facing +Z toward viewer)
        let sleighContainer = SCNNode()
        sleighRigNode.addChildNode(sleighContainer)
        
        let bodyBox = SCNBox(width: 0.72, height: 0.36, length: 1.05, chamferRadius: 0.08)
        bodyBox.materials = [redMat]
        let bodyNode = SCNNode(geometry: bodyBox)
        bodyNode.position = SCNVector3(0, 0.22, -0.25)
        sleighContainer.addChildNode(bodyNode)
        
        // Gold Runners
        let runnersNode = SCNNode()
        for side in [-1.0, 1.0] as [Float] {
            let runnerBar = SCNBox(width: 0.04, height: 0.04, length: 1.35, chamferRadius: 0.015)
            runnerBar.materials = [goldMat]
            let barNode = SCNNode(geometry: runnerBar)
            barNode.position = SCNVector3(side * 0.32, 0.02, -0.20)
            runnersNode.addChildNode(barNode)
            
            // Front curl
            let curl = SCNTorus(ringRadius: 0.12, pipeRadius: 0.02)
            curl.materials = [goldMat]
            let curlNode = SCNNode(geometry: curl)
            curlNode.eulerAngles = SCNVector3(0, 0, Float.pi / 2)
            curlNode.position = SCNVector3(side * 0.32, 0.12, 0.45)
            runnersNode.addChildNode(curlNode)
        }
        sleighContainer.addChildNode(runnersNode)
        self.sleighRunners = runnersNode
        
        // Santa Torso & Head
        let torso = SCNCylinder(radius: 0.22, height: 0.38)
        torso.materials = [redMat]
        let torsoNode = SCNNode(geometry: torso)
        torsoNode.position = SCNVector3(0, 0.48, -0.22)
        sleighContainer.addChildNode(torsoNode)
        
        let head = SCNSphere(radius: 0.13)
        head.materials = [skinMat]
        let headNode = SCNNode(geometry: head)
        headNode.position = SCNVector3(0, 0.76, -0.20)
        sleighContainer.addChildNode(headNode)
        
        // Beard
        let beard = SCNCone(topRadius: 0.12, bottomRadius: 0.02, height: 0.20)
        beard.materials = [whiteTrimMat]
        let beardNode = SCNNode(geometry: beard)
        beardNode.position = SCNVector3(0, 0.68, -0.09)
        beardNode.eulerAngles = SCNVector3(-0.2, 0, 0)
        sleighContainer.addChildNode(beardNode)
        
        // Santa Hat
        let hatCone = SCNCone(topRadius: 0.01, bottomRadius: 0.13, height: 0.26)
        hatCone.materials = [redMat]
        let hatNode = SCNNode(geometry: hatCone)
        hatNode.position = SCNVector3(0, 0.94, -0.22)
        hatNode.eulerAngles = SCNVector3(-0.25, 0, 0)
        sleighContainer.addChildNode(hatNode)
        
        let pom = SCNSphere(radius: 0.04)
        pom.materials = [whiteTrimMat]
        let pomNode = SCNNode(geometry: pom)
        pomNode.position = SCNVector3(0, 0.13, -0.03)
        hatNode.addChildNode(pomNode)
        
        // Toy Sack in back of sleigh
        let sackMat = SCNMaterial()
        sackMat.diffuse.contents = UIColor(red: 0.55, green: 0.35, blue: 0.18, alpha: 1.0)
        let sack = SCNSphere(radius: 0.26)
        sack.materials = [sackMat]
        let sackNode = SCNNode(geometry: sack)
        sackNode.position = SCNVector3(0, 0.46, -0.55)
        sleighContainer.addChildNode(sackNode)
        
        // Reindeer Team (2 rows of 2 + Rudolph lead)
        let deerPositions: [(x: Float, z: Float, isRudolph: Bool)] = [
            (-0.24, 0.95, false), (0.24, 0.95, false),
            (-0.24, 1.65, false), (0.24, 1.65, false),
            ( 0.00, 2.35, true)
        ]
        
        for deer in deerPositions {
            let deerNode = createReindeerNode(isRudolph: deer.isRudolph)
            deerNode.position = SCNVector3(deer.x, 0.22, deer.z)
            sleighRigNode.addChildNode(deerNode)
        }
        
        // Reins connecting sleigh to lead reindeer
        let reinMat = SCNMaterial()
        reinMat.diffuse.contents = goldMat.diffuse.contents
        for side in [-1.0, 1.0] as [Float] {
            let rein = SCNCylinder(radius: 0.008, height: 2.4)
            rein.materials = [reinMat]
            let reinNode = SCNNode(geometry: rein)
            reinNode.eulerAngles = SCNVector3(Float.pi / 2, 0, 0)
            reinNode.position = SCNVector3(side * 0.16, 0.38, 1.15)
            sleighRigNode.addChildNode(reinNode)
        }
    }
    private func createReindeerNode(isRudolph: Bool) -> SCNNode {
        let root = SCNNode()
        let furMat = SCNMaterial()
        furMat.diffuse.contents = UIColor(red: 0.48, green: 0.30, blue: 0.16, alpha: 1.0)
        let antlerMat = SCNMaterial()
        antlerMat.diffuse.contents = UIColor(red: 0.85, green: 0.78, blue: 0.65, alpha: 1.0)
        // Body
        let body = SCNCapsule(capRadius: 0.11, height: 0.48)
        body.materials = [furMat]
        let bodyNode = SCNNode(geometry: body)
        bodyNode.eulerAngles = SCNVector3(Float.pi / 2, 0, 0)
        root.addChildNode(bodyNode)
        // Neck & Head
        let neck = SCNCylinder(radius: 0.06, height: 0.24)
        neck.materials = [furMat]
        let neckNode = SCNNode(geometry: neck)
        neckNode.position = SCNVector3(0, 0.14, 0.18)
        neckNode.eulerAngles = SCNVector3(0.35, 0, 0)
        root.addChildNode(neckNode)
        let head = SCNSphere(radius: 0.085)
        head.materials = [furMat]
        let headNode = SCNNode(geometry: head)
        headNode.position = SCNVector3(0, 0.25, 0.25)
        root.addChildNode(headNode)
        // Nose (Glowing Red for Rudolph)
        let nose = SCNSphere(radius: isRudolph ? 0.032 : 0.022)
        let noseMat = SCNMaterial()
        if isRudolph {
            noseMat.diffuse.contents = UIColor.red
            noseMat.emission.contents = UIColor.red
        } else {
            noseMat.diffuse.contents = UIColor.black
        }
        nose.materials = [noseMat]
        let noseNode = SCNNode(geometry: nose)
        noseNode.position = SCNVector3(0, 0.25, 0.34)
        root.addChildNode(noseNode)
        // Antlers
        for side in [-1.0, 1.0] as [Float] {
            let antler = SCNCylinder(radius: 0.01, height: 0.18)
            antler.materials = [antlerMat]
            let antlerNode = SCNNode(geometry: antler)
            antlerNode.position = SCNVector3(side * 0.05, 0.36, 0.23)
            antlerNode.eulerAngles = SCNVector3(-0.2, 0, side * -0.35)
            root.addChildNode(antlerNode)
        }
        // 4 Animated Legs
        let legOffsets: [(Float, Float)] = [(-0.07, 0.14), (0.07, 0.14), (-0.07, -0.14), (0.07, -0.14)]
        for (lx, lz) in legOffsets {
            let leg = SCNCylinder(radius: 0.022, height: 0.24)
            leg.materials = [furMat]
            let legNode = SCNNode(geometry: leg)
            legNode.position = SCNVector3(lx, -0.14, lz)
            root.addChildNode(legNode)
            reindeerLegs.append(legNode)
        }
        return root
    }
    private func setupStereoCameras() {
        let baseZ: Float = 5.5
        let leftCam = SCNCamera()
        leftCam.fieldOfView = 48
        leftCam.zNear = 0.1
        leftCam.zFar = 100
        leftCameraNode.camera = leftCam
        leftCameraNode.position = SCNVector3(-ipdBaseline / 2.0, 0.3, baseZ)
        let rightCam = SCNCamera()
        rightCam.fieldOfView = 48
        rightCam.zNear = 0.1
        rightCam.zFar = 100
        rightCameraNode.camera = rightCam
        rightCameraNode.position = SCNVector3(ipdBaseline / 2.0, 0.3, baseZ)
        scene.rootNode.addChildNode(leftCameraNode)
        scene.rootNode.addChildNode(rightCameraNode)
        updateCameraOffsets()
    }
    func updateCameraOffsets() {
        let baseZ: Float = 5.5
        leftCameraNode.position.x = -ipdBaseline / 2.0
        rightCameraNode.position.x = ipdBaseline / 2.0
        // Toe-in / convergence target at Z = convergenceZ (screen plane)
        let target = SCNVector3(0, 0.0, convergenceZ)
        leftCameraNode.look(at: target)
        rightCameraNode.look(at: target)
        // Keep baseZ explicit
        leftCameraNode.position.z = baseZ
        rightCameraNode.position.z = baseZ
    }
    /// Evaluates Santa's 3D trajectory at normalized progress [0.0 ... 1.0]:
    /// Phase 1 (0.00 -> 0.55): Flies forward from snowy mountains (-12.5) to maxPopOutZ (+Z out of TV)
    /// Phase 2 (0.55 -> 1.00): Banks right (+X), turns ~85 degrees, and flies off the right edge of the screen
    func applyFlightState(progress tRaw: Double) {
        let t = max(0.0, min(1.0, tRaw))
        let startZ: Float = -12.5
        let peakZ: Float = maxPopOutZ
        var pos = SCNVector3Zero
        var yaw: Float = 0.0
        var roll: Float = 0.0
        var pitch: Float = 0.0
        if t <= 0.55 {
            // Smooth ease-out forward approach toward the viewer
            let u = Float(t / 0.55)
            let eased = 1.0 - pow(1.0 - u, 2.2)
            pos.z = startZ + (peakZ - startZ) * eased
            pos.x = sin(u * Float.pi) * -0.45 // Slight graceful S-curve
            pos.y = -0.6 + sin(u * Float.pi * 1.5) * 0.25 + u * 0.45
            pitch = -0.06 * cos(u * Float.pi)
            roll = sin(u * Float.pi * 2.0) * 0.08
            yaw = 0.0
        } else {
            // Turn right (+X) at maximum Z projection and fly off-screen
            let u = Float((t - 0.55) / 0.45)
            let turnEase = u * u * (3.0 - 2.0 * u)
            // Sweeping arc to the right (+X) while lingering near peak Z before exiting
            pos.x = pow(u, 1.55) * 7.8
            pos.z = peakZ - pow(u, 1.8) * 1.6
            pos.y = -0.15 + u * 0.95
            // Rotate sleigh heading right (+X is +pi/2 around Y)
            yaw = turnEase * (Float.pi * 0.54)
            // Bank sharply into the right turn
            roll = -sin(min(1.0, u * 1.3) * Float.pi) * 0.42
            pitch = -0.10 * turnEase
        }
        sleighRigNode.position = pos
        sleighRigNode.eulerAngles = SCNVector3(pitch, yaw, roll)
        // Scale slightly so close-up pop-out stays comfortably framed inside stereo overlap
        let scale: Float = 0.72
        sleighRigNode.scale = SCNVector3(scale, scale, scale)
        // Galloping reindeer legs cycle
        let gallopPhase = Float(t * totalDuration * 11.0)
        for (idx, leg) in reindeerLegs.enumerated() {
            let offset: Float = (idx % 2 == 0) ? 0.0 : Float.pi
            leg.eulerAngles.x = sin(gallopPhase + offset) * 0.55
        }
    }
}
