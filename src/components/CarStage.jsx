import { Suspense, useEffect, useState } from 'react'
import { Canvas } from '@react-three/fiber'
import { useGLTF, OrbitControls, Environment } from '@react-three/drei'
import LoadBoundary from './LoadBoundary'

const CARS = [
  { src: '/porsche_gt3_rs.glb',    scale: 1.0, position: [0, -0.3, 0] },
  { src: '/audi_rs6gt_avant.glb',  scale: 1.1, position: [0, -0.4, 0] },
]

function CarModel({ car }) {
  const { scene } = useGLTF(car.src)
  return <primitive object={scene} scale={car.scale} position={car.position} rotation={[0, -0.4, 0]} />
}

/** The turning car. Loaded on its own, because the 3D code and models are heavy. */
export default function CarStage() {
  const [car] = useState(() => CARS[Math.floor(Math.random() * CARS.length)])

  useEffect(() => {
    const t = setTimeout(() => window.dispatchEvent(new Event('resize')), 50)
    return () => clearTimeout(t)
  }, [])

  return (
    <Canvas
      camera={{ position: [6, 2.5, 6], fov: 38 }}
      gl={{ antialias: true }}
      style={{ width: '100%', height: '100%' }}
      resize={{ debounce: 0, offsetSize: true }}
    >
      <ambientLight intensity={0.4} />
      <directionalLight position={[5, 8, 5]} intensity={1.2} />
      <LoadBoundary>
        <Suspense fallback={null}>
          <Environment preset="night" />
        </Suspense>
      </LoadBoundary>
      <LoadBoundary>
        <Suspense fallback={null}>
          <CarModel car={car} />
        </Suspense>
      </LoadBoundary>
      <OrbitControls enableZoom={false} enablePan={false} autoRotate autoRotateSpeed={1.2} />
    </Canvas>
  )
}
