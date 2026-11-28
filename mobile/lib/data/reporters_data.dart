class Reporter {
  final int id;
  final String fullName;
  final String slug;
  final String position;
  final String role;
  final List<String> skills;
  final String photoUrl;
  final String bio;

  const Reporter({
    required this.id,
    required this.fullName,
    required this.slug,
    required this.position,
    required this.role,
    required this.skills,
    this.photoUrl = '',
    this.bio = '',
  });

  String get avatarUrl => photoUrl.isNotEmpty
      ? photoUrl
      : 'https://ui-avatars.com/api/?name=${Uri.encodeComponent(fullName)}&background=102A43&color=fff&size=128';
}

const List<Reporter> defaultReportersList = [
  Reporter(
    id: 1,
    fullName: "Gatot Setia Budi",
    slug: "gatot-setia-budi",
    position: "Super Admin",
    role: "super_admin",
    skills: ["Manajemen Redaksi", "Kebijakan Publik", "Investigasi Utama"],
    bio: "Memimpin kebijakan redaksional serta integritas jurnalistik Magelang Ekspres dan koran Kedu Raya.",
  ),
  Reporter(
    id: 2,
    fullName: "Wiwid Arif",
    slug: "wiwid-arif",
    position: "Admin/Wartawan",
    role: "admin",
    skills: ["Liputan Utama", "Perkotaan", "Jurnalisme Lapangan"],
    bio: "Jurnalis senior peliput isu strategis perkotaan dan pemerintahan Kota Magelang.",
  ),
  Reporter(
    id: 3,
    fullName: "Sutarjo",
    slug: "sutarjo",
    position: "Admin",
    role: "admin",
    skills: ["Manajemen Sistem", "Sirkulasi E-Paper", "Verifikasi Data"],
    bio: "Penanggung jawab sirkulasi e-paper digital dan sistem langganan pembaca setia.",
  ),
  Reporter(
    id: 4,
    fullName: "Malik Salman",
    slug: "malik-salman",
    position: "Admin/Redaktur",
    role: "editor",
    skills: ["Penyuntingan Berita", "Politik & Hukum", "Opini Publik"],
    bio: "Redaktur desk politik, hukum, dan tata kelola pemerintahan daerah.",
  ),
  Reporter(
    id: 5,
    fullName: "Rokhim",
    slug: "rokhim",
    position: "Admin (Pengunggah Konten)",
    role: "admin",
    skills: ["Manajemen Konten", "Publikasi E-Paper", "Multimedia"],
    bio: "Koordinator publikasi naskah digital dan multimedia Magelang Ekspres.",
  ),
  Reporter(
    id: 6,
    fullName: "Rifki",
    slug: "rifki",
    position: "Admin (Pengunggah Konten)",
    role: "admin",
    skills: ["Unggah Berita & PDF", "Distribusi Digital", "Optimasi Media"],
    bio: "Spesialis produksi distribusi digital dan tata letak lembaran e-paper.",
  ),
  Reporter(
    id: 7,
    fullName: "Nur Imron Rosadi",
    slug: "nur-imron-rosadi",
    position: "Redaktur",
    role: "editor",
    skills: ["Redaktur Berita", "Kedu Raya", "Ekonomi Daerah"],
    bio: "Redaktur desk ekonomi regional dan liputan mendalam seputar Kedu Raya.",
  ),
  Reporter(
    id: 8,
    fullName: "Joko Suroso",
    slug: "joko-suroso",
    position: "Redaktur",
    role: "editor",
    skills: ["Redaktur Pelaksana", "Hukum & Kriminal", "Investigasi"],
    bio: "Redaktur pelaksana yang mengawal akurasi berita dan investigasi hukum.",
  ),
  Reporter(
    id: 9,
    fullName: "Heni Agusningtyas",
    slug: "heni-agusningtyas",
    position: "Wartawan",
    role: "reporter",
    skills: ["Kota Magelang", "Pendidikan", "Sosial Budaya"],
    bio: "Wartawati spesialisasi liputan pendidikan, kebudayaan, dan dinamika sosial kemasyarakatan.",
  ),
  Reporter(
    id: 10,
    fullName: "Setyo Wuwuh",
    slug: "setyo-wuwuh",
    position: "Wartawan",
    role: "reporter",
    skills: ["Kabupaten Magelang", "Pertanian", "Pembangunan Desa"],
    bio: "Jurnalis lapangan peliput sektor pertanian hortikultura dan potensi desa wisata lereng Sumbing-Merbabu.",
  ),
  Reporter(
    id: 11,
    fullName: "Eko Sutopo",
    slug: "eko-sutopo",
    position: "Wartawan",
    role: "reporter",
    skills: ["Olahraga", "Komunitas", "Peristiwa"],
    bio: "Peliput kompetisi olahraga daerah, komunitas pemuda, dan peristiwa terkini.",
  ),
  Reporter(
    id: 12,
    fullName: "Agus Supriyadi",
    slug: "agus-supriyadi",
    position: "Wartawan",
    role: "reporter",
    skills: ["Pemerintahan Daerah", "DPRD", "Infrastruktur"],
    bio: "Wartawan pos gedung dewan dan kebijakan infrastruktur publik Magelang.",
  ),
  Reporter(
    id: 13,
    fullName: "Denisa Putri",
    slug: "denisa-putri",
    position: "Wartawan",
    role: "reporter",
    skills: ["Wisata Borobudur", "UMKM", "Gaya Hidup"],
    bio: "Jurnalis kreatif peliput pariwisata super prioritas Borobudur dan geliat UMKM lokal.",
  ),
  Reporter(
    id: 14,
    fullName: "Septiana Syakira",
    slug: "septiana-syakira",
    position: "Wartawan",
    role: "reporter",
    skills: ["Kuliner Magelang", "Kampus Untidar", "Generasi Muda"],
    bio: "Peliput tren kuliner khas wong Kedu, aktivitas akademik mahasiswa, dan inovasi anak muda.",
  ),
];

