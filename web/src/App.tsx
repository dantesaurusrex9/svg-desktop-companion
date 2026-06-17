import { Hero } from './Hero.tsx';
import { Install } from './Install.tsx';
import { Gallery } from './Gallery.tsx';
import { Footer } from './Footer.tsx';

export default function App() {
  return (
    <div className="page">
      <Hero />
      <Install />
      <Gallery />
      <Footer />
    </div>
  );
}
