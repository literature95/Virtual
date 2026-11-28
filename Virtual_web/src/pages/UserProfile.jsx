import { useParams } from 'react-router-dom';
import CreatorProfile from '../components/CreatorProfile';

export default function UserProfile() {
  const { id } = useParams();
  return <CreatorProfile id={id} />;
}
