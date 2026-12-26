class TeamMember {
  const TeamMember(
    this.name,
    this.role, {
    this.responsibilities = '',
    this.technologies = const [],
    this.email = '',
    this.github = '',
  });

  final String name;
  final String role;
  final String responsibilities;
  final List<String> technologies;
  final String email;
  final String github;
}

const teamMembers = [
  TeamMember(
    'Alireza Beik Mohammadlou',
    'Project Lead & CPU Emulation',
    responsibilities: 'Leads project planning and develops the Cortex-M3 emulation that runs firmware.',
    technologies: ['Unicorn', 'Cortex-M3'],
    github: 'alireza-iBM',
  ),
  TeamMember(
    'Arya Shamsi',
    'LPC1768 Hardware & Peripherals',
    responsibilities: 'Models register behavior, GPIO, and interrupt handling for the LPC1768.',
    technologies: ['Registers', 'GPIO', 'NVIC'],
    github: 'ariashamsi2496',
  ),
  TeamMember(
    'Ali Naderi',
    'Backend & API',
    responsibilities: 'Maintains the simulation backend and the API that connects it to the desktop app.',
    technologies: ['Flask', 'WebSocket'],
    github: 'Alinaderiii99',
  ),
  TeamMember(
    'Hasti Shamsini',
    'Desktop IDE',
    responsibilities: 'Develops the desktop editor and its project, build, and run workflows.',
    technologies: ['Flutter', 'UI'],
    github: 'hastishamsini',
  ),
  TeamMember(
    'Fatemeh Sadat Iravani',
    'Circuit Design & Board View',
    responsibilities: 'Translates board schematics and pin mappings into an interactive view for wiring circuits.',
    technologies: ['Schematics', 'Pin Mapping'],
    github: 'ftmhirvni',
  ),
  TeamMember(
    'Mahdi Baroozane',
    'Toolchain & Debugger',
    responsibilities: 'Integrates firmware compilation and debugging tools for inspecting running code.',
    technologies: ['ARM C/C++', 'GDB'],
    github: 'Mahdi-Br',
  ),
  TeamMember(
    'Reyhaneh Jebraeili',
    'Lab Tools & Persistence',
    responsibilities: 'Develops live instrument monitoring and storage for simulator settings and saved work.',
    technologies: ['Monitoring', 'Database'],
    github: 'reyhanehjebraeili',
  ),
];
