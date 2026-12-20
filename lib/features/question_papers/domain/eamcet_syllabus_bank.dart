import 'dart:math';

import 'question_paper_models.dart';

class SyllabusConceptSpec {
  const SyllabusConceptSpec({
    required this.chapter,
    required this.concept,
  });

  final String chapter;
  final String concept;
}

/// Curated AP/TS EAMCET syllabus concept bank ensuring all Q1..Q160 sub-agents
/// receive non-overlapping chapters, sub-concepts, difficulties, and question types.
class EamcetSyllabusBank {
  EamcetSyllabusBank._();

  static const List<String> archetypes = [
    'Numerical',
    'Conceptual',
    'Formula Application',
    'Analytical',
    'Statement Check',
    'Comparative',
  ];

  static const List<SyllabusConceptSpec> mathematicsConcepts = [
    SyllabusConceptSpec(chapter: 'Functions', concept: 'Domain and range of real functions'),
    SyllabusConceptSpec(chapter: 'Functions', concept: 'One-one, onto and inverse functions'),
    SyllabusConceptSpec(chapter: 'Mathematical Induction', concept: 'Divisibility and summation identities'),
    SyllabusConceptSpec(chapter: 'Matrices', concept: 'Matrix multiplication and transpose properties'),
    SyllabusConceptSpec(chapter: 'Determinants', concept: 'Properties of determinants and cofactors'),
    SyllabusConceptSpec(chapter: 'Matrices', concept: 'Adjoint, inverse and rank of matrices'),
    SyllabusConceptSpec(chapter: 'Matrices', concept: 'Consistency of linear equations (Cramer/Gauss)'),
    SyllabusConceptSpec(chapter: 'Complex Numbers', concept: 'Modulus, amplitude and conjugate geometry'),
    SyllabusConceptSpec(chapter: 'Complex Numbers', concept: 'Square root and Argand plane loci'),
    SyllabusConceptSpec(chapter: 'De Moivre Theorem', concept: 'nth roots of unity and omega identities'),
    SyllabusConceptSpec(chapter: 'De Moivre Theorem', concept: 'Powers of complex numbers in polar form'),
    SyllabusConceptSpec(chapter: 'Quadratic Expressions', concept: 'Nature of roots and discriminant conditions'),
    SyllabusConceptSpec(chapter: 'Quadratic Expressions', concept: 'Sign of quadratic and extremum values'),
    SyllabusConceptSpec(chapter: 'Theory of Equations', concept: 'Symmetric functions of roots of cubic/biquadratic'),
    SyllabusConceptSpec(chapter: 'Theory of Equations', concept: 'Transformation of roots and multiple roots'),
    SyllabusConceptSpec(chapter: 'Permutations', concept: 'Linear and circular arrangements with constraints'),
    SyllabusConceptSpec(chapter: 'Permutations', concept: 'Dictionary rank and digit formation problems'),
    SyllabusConceptSpec(chapter: 'Combinations', concept: 'Selection committees and geometrical counting'),
    SyllabusConceptSpec(chapter: 'Combinations', concept: 'Divisors count and distribution into groups'),
    SyllabusConceptSpec(chapter: 'Binomial Theorem', concept: 'Middle term, greatest term and independent term'),
    SyllabusConceptSpec(chapter: 'Binomial Theorem', concept: 'Binomial coefficient identities and approximations'),
    SyllabusConceptSpec(chapter: 'Partial Fractions', concept: 'Decomposition of non-repeated and repeated factors'),
    SyllabusConceptSpec(chapter: 'Trigonometry', concept: 'Compound and multiple angle identities'),
    SyllabusConceptSpec(chapter: 'Trigonometry', concept: 'Sub-multiple angles and conditional identities'),
    SyllabusConceptSpec(chapter: 'Trigonometry', concept: 'Range and maximum/minimum of trig expressions'),
    SyllabusConceptSpec(chapter: 'Trigonometric Equations', concept: 'General solutions of sin/cos/tan equations'),
    SyllabusConceptSpec(chapter: 'Inverse Trigonometry', concept: 'Principal values and sum of inverse tangents'),
    SyllabusConceptSpec(chapter: 'Hyperbolic Functions', concept: 'Identities and inverse hyperbolic logarithmic form'),
    SyllabusConceptSpec(chapter: 'Properties of Triangles', concept: 'Sine, cosine and projection rules'),
    SyllabusConceptSpec(chapter: 'Properties of Triangles', concept: 'Inradius, circumradius and exradii relations'),
    SyllabusConceptSpec(chapter: 'Heights & Distances', concept: 'Angles of elevation and depression problems'),
    SyllabusConceptSpec(chapter: 'Vectors', concept: 'Linear combination, collinearity and section formula'),
    SyllabusConceptSpec(chapter: 'Vectors', concept: 'Dot product, projection and work done'),
    SyllabusConceptSpec(chapter: 'Vectors', concept: 'Cross product, area of parallelogram/triangle'),
    SyllabusConceptSpec(chapter: 'Vectors', concept: 'Scalar triple product and coplanarity'),
    SyllabusConceptSpec(chapter: 'Vectors', concept: 'Vector triple product and perpendicular component'),
    SyllabusConceptSpec(chapter: 'Dispersion', concept: 'Variance and standard deviation of grouped data'),
    SyllabusConceptSpec(chapter: 'Probability', concept: 'Classical sample space and card/dice odds'),
    SyllabusConceptSpec(chapter: 'Probability', concept: 'Addition theorem and mutually exclusive events'),
    SyllabusConceptSpec(chapter: 'Probability', concept: 'Conditional probability and independent events'),
    SyllabusConceptSpec(chapter: 'Probability', concept: 'Total probability and Bayes theorem'),
    SyllabusConceptSpec(chapter: 'Random Variables', concept: 'Probability distribution expectation and variance'),
    SyllabusConceptSpec(chapter: 'Random Variables', concept: 'Binomial and Poisson distribution parameters'),
    SyllabusConceptSpec(chapter: 'Locus', concept: 'Equation of locus under distance/area conditions'),
    SyllabusConceptSpec(chapter: 'Transformation of Axes', concept: 'Translation and rotation of coordinate axes'),
    SyllabusConceptSpec(chapter: 'Straight Lines', concept: 'Slope-intercept, normal form and concurrency'),
    SyllabusConceptSpec(chapter: 'Straight Lines', concept: 'Angle between lines, foot of perpendicular and image'),
    SyllabusConceptSpec(chapter: 'Pair of Straight Lines', concept: 'Homogeneous degree-2 equations and angle between'),
    SyllabusConceptSpec(chapter: 'Pair of Straight Lines', concept: 'General second-degree equation and point of intersection'),
    SyllabusConceptSpec(chapter: '3D Coordinates', concept: 'Section ratio, centroid and tetrahedron vertices'),
    SyllabusConceptSpec(chapter: 'Direction Cosines', concept: 'DCs/DRs and angle between skew lines'),
    SyllabusConceptSpec(chapter: 'The Plane', concept: 'Plane equations, normal distance and angle between planes'),
    SyllabusConceptSpec(chapter: 'Circle', concept: 'Standard/general equation, center and chord length'),
    SyllabusConceptSpec(chapter: 'Circle', concept: 'Tangent condition, pole, polar and pair of tangents'),
    SyllabusConceptSpec(chapter: 'Circle', concept: 'Relative positions of two circles and common tangents'),
    SyllabusConceptSpec(chapter: 'System of Circles', concept: 'Orthogonal circles and radical axis/center'),
    SyllabusConceptSpec(chapter: 'Parabola', concept: 'Focus, vertex, directrix and latus rectum'),
    SyllabusConceptSpec(chapter: 'Parabola', concept: 'Parametric tangent/normal and focal chord properties'),
    SyllabusConceptSpec(chapter: 'Ellipse', concept: 'Eccentricity, foci, directrices and auxiliary circle'),
    SyllabusConceptSpec(chapter: 'Ellipse', concept: 'Tangent/normal equations and director circle'),
    SyllabusConceptSpec(chapter: 'Hyperbola', concept: 'Asymptotes, eccentricity and conjugate hyperbola'),
    SyllabusConceptSpec(chapter: 'Hyperbola', concept: 'Rectangular hyperbola and tangent conditions'),
    SyllabusConceptSpec(chapter: 'Limits', concept: 'Algebraic, trig and L-Hospital standard limits'),
    SyllabusConceptSpec(chapter: 'Limits', concept: 'Exponential 1^infinity form and sandwich limits'),
    SyllabusConceptSpec(chapter: 'Continuity', concept: 'Left/right continuity and removable discontinuities'),
    SyllabusConceptSpec(chapter: 'Differentiation', concept: 'Chain rule, implicit and logarithmic differentiation'),
    SyllabusConceptSpec(chapter: 'Differentiation', concept: 'Parametric derivatives and higher-order derivatives'),
    SyllabusConceptSpec(chapter: 'Derivatives Apps', concept: 'Errors, approximations and rate measures'),
    SyllabusConceptSpec(chapter: 'Derivatives Apps', concept: 'Length of tangent/normal, subtangent and angle'),
    SyllabusConceptSpec(chapter: 'Derivatives Apps', concept: 'Rolle theorem and Lagrange Mean Value theorem'),
    SyllabusConceptSpec(chapter: 'Derivatives Apps', concept: 'Monotonicity and local maxima/minima'),
    SyllabusConceptSpec(chapter: 'Indefinite Integrals', concept: 'Substitution method and standard rational forms'),
    SyllabusConceptSpec(chapter: 'Indefinite Integrals', concept: 'Integration by parts and e^x(f+f\') rule'),
    SyllabusConceptSpec(chapter: 'Indefinite Integrals', concept: 'Irrational and trig reduction integrals'),
    SyllabusConceptSpec(chapter: 'Definite Integrals', concept: 'King property (f(a+b-x)) and odd/even symmetry'),
    SyllabusConceptSpec(chapter: 'Definite Integrals', concept: 'Periodic properties and limit of a Riemann sum'),
    SyllabusConceptSpec(chapter: 'Definite Integrals', concept: 'Leibniz differentiation under integral sign'),
    SyllabusConceptSpec(chapter: 'Areas', concept: 'Area enclosed between parabola, line and circle'),
    SyllabusConceptSpec(chapter: 'Differential Equations', concept: 'Order/degree, variable separable and homogeneous'),
    SyllabusConceptSpec(chapter: 'Differential Equations', concept: 'Linear first-order integrating factor (dy/dx + Py = Q)'),
  ];

  static const List<SyllabusConceptSpec> physicsConcepts = [
    SyllabusConceptSpec(chapter: 'Units & Dimensions', concept: 'Dimensional formulas and percentage error propagation'),
    SyllabusConceptSpec(chapter: 'Motion in 1D', concept: 'Equations of uniformly accelerated motion and v-t graphs'),
    SyllabusConceptSpec(chapter: 'Motion in a Plane', concept: 'Projectile trajectory, range, time of flight and relative velocity'),
    SyllabusConceptSpec(chapter: 'Laws of Motion', concept: 'Newton laws, connected blocks, tension and impulse'),
    SyllabusConceptSpec(chapter: 'Friction', concept: 'Static/kinetic friction on inclined plane and minimum force'),
    SyllabusConceptSpec(chapter: 'Work Energy Power', concept: 'Work-energy theorem, spring potential and variable force'),
    SyllabusConceptSpec(chapter: 'Collisions', concept: '1D elastic/inelastic collisions and coefficient of restitution'),
    SyllabusConceptSpec(chapter: 'Rotational Motion', concept: 'Moment of inertia, parallel/perpendicular axes'),
    SyllabusConceptSpec(chapter: 'Rolling Dynamics', concept: 'Torque, angular momentum conservation and rolling on incline'),
    SyllabusConceptSpec(chapter: 'Gravitation', concept: 'Variation of g with altitude/depth and escape velocity'),
    SyllabusConceptSpec(chapter: 'Gravitation', concept: 'Kepler laws and orbital velocity/energy of satellites'),
    SyllabusConceptSpec(chapter: 'Elasticity', concept: 'Young modulus, Poisson ratio and elastic strain energy'),
    SyllabusConceptSpec(chapter: 'Fluids', concept: 'Surface tension, excess pressure in drops/bubbles and capillarity'),
    SyllabusConceptSpec(chapter: 'Fluid Dynamics', concept: 'Terminal velocity (Stokes law), continuity and Bernoulli'),
    SyllabusConceptSpec(chapter: 'Thermal Physics', concept: 'Calorimetry, linear/volume expansion and conduction'),
    SyllabusConceptSpec(chapter: 'Thermodynamics', concept: 'First law, isothermal/adiabatic work and Cp/Cv relation'),
    SyllabusConceptSpec(chapter: 'Thermodynamics', concept: 'Carnot heat engine efficiency and refrigerator COP'),
    SyllabusConceptSpec(chapter: 'Kinetic Theory', concept: 'RMS speed, pressure of ideal gas and degrees of freedom'),
    SyllabusConceptSpec(chapter: 'Oscillations', concept: 'SHM displacement, velocity, acceleration and simple pendulum'),
    SyllabusConceptSpec(chapter: 'Oscillations', concept: 'Spring-mass combinations and SHM kinetic/potential energy'),
    SyllabusConceptSpec(chapter: 'Waves', concept: 'Progressive wave equation, beats and stretched strings'),
    SyllabusConceptSpec(chapter: 'Sound Waves', concept: 'Organ pipe harmonics and Doppler effect frequency'),
    SyllabusConceptSpec(chapter: 'Ray Optics', concept: 'Mirror/lens combination power, Snell law and TIR prism'),
    SyllabusConceptSpec(chapter: 'Optical Instruments', concept: 'Microscope/telescope magnification and chromatic dispersion'),
    SyllabusConceptSpec(chapter: 'Wave Optics', concept: 'Young double slit fringe width, diffraction and Brewster angle'),
    SyllabusConceptSpec(chapter: 'Electrostatics', concept: 'Coulomb force, electric field, dipole torque and Gauss flux'),
    SyllabusConceptSpec(chapter: 'Capacitance', concept: 'Parallel plate capacitor with dielectric and series/parallel energy'),
    SyllabusConceptSpec(chapter: 'Current Electricity', concept: 'Drift velocity, Ohm law, color code and temperature resistance'),
    SyllabusConceptSpec(chapter: 'Circuits', concept: 'Kirchhoff laws, Wheatstone bridge, meter bridge and potentiometer'),
    SyllabusConceptSpec(chapter: 'Magnetism', concept: 'Biot-Savart law, circular loop field and Ampere circuital law'),
    SyllabusConceptSpec(chapter: 'Magnetic Force', concept: 'Lorentz force, cyclotron radius and galvanometer conversion'),
    SyllabusConceptSpec(chapter: 'Earth Magnetism', concept: 'Dip, declination and dia/para/ferromagnetic susceptibility'),
    SyllabusConceptSpec(chapter: 'EMI', concept: 'Faraday/Lenz laws, motional EMF and self/mutual inductance'),
    SyllabusConceptSpec(chapter: 'Alternating Current', concept: 'RMS/average values, LCR resonance, Q-factor and transformer'),
    SyllabusConceptSpec(chapter: 'EM Waves', concept: 'Maxwell equations, EM wave speed E/B and spectrum uses'),
    SyllabusConceptSpec(chapter: 'Dual Nature', concept: 'Einstein photoelectric effect, stopping potential and de Broglie'),
    SyllabusConceptSpec(chapter: 'Atoms', concept: 'Bohr radius/energy levels and hydrogen spectral series'),
    SyllabusConceptSpec(chapter: 'Nuclei', concept: 'Binding energy, mass defect and radioactive half-life decay'),
    SyllabusConceptSpec(chapter: 'Semiconductors', concept: 'p-n diode I-V, Zener regulator and rectifier ripples'),
    SyllabusConceptSpec(chapter: 'Logic Gates', concept: 'AND, OR, NOT, NAND, NOR truth tables and combinations'),
  ];

  static const List<SyllabusConceptSpec> chemistryConcepts = [
    SyllabusConceptSpec(chapter: 'Atomic Structure', concept: 'Quantum numbers, Bohr energy and Heisenberg uncertainty'),
    SyllabusConceptSpec(chapter: 'Atomic Structure', concept: 'Orbitals, nodes and electronic configurations (Aufbau)'),
    SyllabusConceptSpec(chapter: 'Periodic Table', concept: 'Ionization enthalpy, electron gain and electronegativity trends'),
    SyllabusConceptSpec(chapter: 'Chemical Bonding', concept: 'VSEPR geometry, dipole moment and sp/sp2/sp3 hybridization'),
    SyllabusConceptSpec(chapter: 'Molecular Orbitals', concept: 'MOT bond order, paramagnetism (O2, N2, CO) and H-bonding'),
    SyllabusConceptSpec(chapter: 'States of Matter', concept: 'Dalton partial pressure, Graham effusion and van der Waals'),
    SyllabusConceptSpec(chapter: 'Stoichiometry', concept: 'Mole concept, limiting reagent and oxidation number balancing'),
    SyllabusConceptSpec(chapter: 'Thermodynamics', concept: 'Enthalpy of formation/combustion (Hess law) and entropy/Gibbs'),
    SyllabusConceptSpec(chapter: 'Chemical Equilibrium', concept: 'Kp-Kc relationship, reaction quotient and Le Chatelier principle'),
    SyllabusConceptSpec(chapter: 'Ionic Equilibrium', concept: 'pH of weak acid/base, buffer Henderson equation and Ksp'),
    SyllabusConceptSpec(chapter: 'Solutions', concept: 'Raoult law, elevation in BP, depression in FP and van t Hoff factor'),
    SyllabusConceptSpec(chapter: 'Electrochemistry', concept: 'Nernst equation, EMF and Kohlrausch molar conductance'),
    SyllabusConceptSpec(chapter: 'Electrochemistry', concept: 'Faraday laws of electrolysis and fuel/lead-acid cells'),
    SyllabusConceptSpec(chapter: 'Chemical Kinetics', concept: 'Order, molecularity, zero/first-order half-life and Arrhenius'),
    SyllabusConceptSpec(chapter: 'Solid State', concept: 'BCC/FCC packing efficiency, voids and crystal density defects'),
    SyllabusConceptSpec(chapter: 'Surface Chemistry', concept: 'Freundlich isotherm, Hardy-Schulze coagulation and catalysis'),
    SyllabusConceptSpec(chapter: 'Hydrogen & Water', concept: 'Hardness of water, H2O2 volume strength and hydrides'),
    SyllabusConceptSpec(chapter: 's-Block Elements', concept: 'Alkali/alkaline earth reactivity, anomalous Li/Be and plaster/cement'),
    SyllabusConceptSpec(chapter: 'Group 13 Elements', concept: 'Boron hydrides, borax bead test and inert pair effect'),
    SyllabusConceptSpec(chapter: 'Group 14 Elements', concept: 'Allotropes of carbon, silicones and silicates'),
    SyllabusConceptSpec(chapter: 'Group 15 Elements', concept: 'Oxoacids of N/P, Haber ammonia and Ostwald process'),
    SyllabusConceptSpec(chapter: 'Group 16 & 17', concept: 'Sulfuric contact process, interhalogens and oxoacids of Cl'),
    SyllabusConceptSpec(chapter: 'Group 18 Noble Gases', concept: 'Xenon fluorides/oxyfluorides geometry and hybridization'),
    SyllabusConceptSpec(chapter: 'd & f-Block', concept: 'Lanthanoid contraction, magnetic moment and KMnO4/K2Cr2O7'),
    SyllabusConceptSpec(chapter: 'Coordination Compounds', concept: 'IUPAC naming, isomerism and crystal field splitting energy'),
    SyllabusConceptSpec(chapter: 'Coordination Compounds', concept: 'VBT hybridization, color and spectrochemical series'),
    SyllabusConceptSpec(chapter: 'Metallurgy', concept: 'Froth flotation, Ellingham diagram and zone/electrolytic refining'),
    SyllabusConceptSpec(chapter: 'GOC Fundamentals', concept: 'Inductive, resonance, hyperconjugation and carbocation stability'),
    SyllabusConceptSpec(chapter: 'Isomerism', concept: 'Geometrical E/Z, optical chirality and R/S stereochemistry'),
    SyllabusConceptSpec(chapter: 'Hydrocarbons', concept: 'Alkane halogenation, Markovnikov addition and ozonolysis'),
    SyllabusConceptSpec(chapter: 'Aromatic Hydrocarbons', concept: 'Huckel aromaticity and Friedel-Crafts/nitration directing'),
    SyllabusConceptSpec(chapter: 'Haloalkanes', concept: 'SN1/SN2 reactivity order, Saytzeff elimination and Grignard'),
    SyllabusConceptSpec(chapter: 'Alcohols & Phenols', concept: 'Lucas test, acidic strength of substituted phenols and Reimer-Tiemann'),
    SyllabusConceptSpec(chapter: 'Ethers', concept: 'Williamson ether synthesis and HI cleavage selectivity'),
    SyllabusConceptSpec(chapter: 'Aldehydes & Ketones', concept: 'Aldol condensation, Cannizzaro reaction and Tollen/Fehling tests'),
    SyllabusConceptSpec(chapter: 'Carboxylic Acids', concept: 'Acid strength ranking, HVZ reaction and esterification'),
    SyllabusConceptSpec(chapter: 'Amines', concept: 'Basicity in gas/aqueous phase, Hinsberg test and Sandmeyer'),
    SyllabusConceptSpec(chapter: 'Biomolecules', concept: 'Reducing/non-reducing sugars, zwitterion, peptide and DNA/RNA'),
    SyllabusConceptSpec(chapter: 'Polymers', concept: 'Addition vs condensation monomers (Nylon-6,6, Bakelite, Buna-S)'),
    SyllabusConceptSpec(chapter: 'Environmental & Daily Chem', concept: 'Antacids, analgesics, greenhouse gases and BOD calculation'),
  ];

  static const List<SyllabusConceptSpec> botanyConcepts = [
    SyllabusConceptSpec(chapter: 'Biological Classification', concept: 'Five-kingdom traits, fungi classes and lichens'),
    SyllabusConceptSpec(chapter: 'Plant Kingdom', concept: 'Algae pigments, bryophytes, pteridophytes and alternation'),
    SyllabusConceptSpec(chapter: 'Plant Morphology', concept: 'Root/stem modifications, phyllotaxy and inflorescence types'),
    SyllabusConceptSpec(chapter: 'Floral Morphology', concept: 'Aestivation, placentation and Fabaceae/Solanaceae/Liliaceae'),
    SyllabusConceptSpec(chapter: 'Plant Anatomy', concept: 'Simple/complex tissues, vascular bundles and secondary growth'),
    SyllabusConceptSpec(chapter: 'Cell Biology', concept: 'Prokaryotic vs eukaryotic organelles and fluid mosaic membrane'),
    SyllabusConceptSpec(chapter: 'Cell Division', concept: 'Mitosis stages, meiosis prophase-I (crossing over) and ploidy'),
    SyllabusConceptSpec(chapter: 'Biomolecules', concept: 'Enzyme kinetics, Km/inhibitors and cofactors'),
    SyllabusConceptSpec(chapter: 'Transport in Plants', concept: 'Water potential, osmosis, transpiration pull and stomatal opening'),
    SyllabusConceptSpec(chapter: 'Mineral Nutrition', concept: 'Essential macro/micronutrients and biological N2 fixation'),
    SyllabusConceptSpec(chapter: 'Photosynthesis', concept: 'Light reaction (PSI/PSII), Z-scheme and chemiosmotic ATP'),
    SyllabusConceptSpec(chapter: 'Photosynthesis', concept: 'Calvin C3 cycle, C4 Hatch-Slack pathway and photorespiration'),
    SyllabusConceptSpec(chapter: 'Plant Respiration', concept: 'Glycolysis, Krebs cycle, ETS ATP yield and RQ values'),
    SyllabusConceptSpec(chapter: 'Plant Growth', concept: 'Auxins, gibberellins, cytokinins, ABA, ethylene and photoperiodism'),
    SyllabusConceptSpec(chapter: 'Plant Reproduction', concept: 'Microsporogenesis, megasporogenesis and double fertilization'),
    SyllabusConceptSpec(chapter: 'Angiosperms', concept: 'Outbreeding devices, endosperm types and apomixis/polyembryony'),
    SyllabusConceptSpec(chapter: 'Principles of Inheritance', concept: 'Mendel monohybrid/dihybrid crosses and incomplete dominance'),
    SyllabusConceptSpec(chapter: 'Molecular Genetics', concept: 'Linkage, recombination mapping and sex-linked disorders'),
    SyllabusConceptSpec(chapter: 'Molecular Basis', concept: 'DNA semiconservative replication, Meselson-Stahl and enzymes'),
    SyllabusConceptSpec(chapter: 'Transcription & Translation', concept: 'Genetic code degeneracy, tRNA and Lac operon regulation'),
    SyllabusConceptSpec(chapter: 'Biotechnology Principles', concept: 'Restriction enzymes (EcoRI), gel electrophoresis and pBR322 vector'),
    SyllabusConceptSpec(chapter: 'Biotech Processes', concept: 'PCR amplification steps, bioreactors and downstream processing'),
    SyllabusConceptSpec(chapter: 'Biotech Applications', concept: 'Bt cotton, RNAi pest resistance, recombinant insulin and gene therapy'),
    SyllabusConceptSpec(chapter: 'Microbes in Welfare', concept: 'Antibiotics, sewage BOD treatment, biogas and biofertilizers'),
    SyllabusConceptSpec(chapter: 'Plant Breeding', concept: 'Hybridization, somaclonal tissue culture and biofortification'),
    SyllabusConceptSpec(chapter: 'Taxonomy', concept: 'ICBN binomial rules and taxonomic hierarchy'),
    SyllabusConceptSpec(chapter: 'Virology', concept: 'TMV, bacteriophages, viroids and prions structure'),
    SyllabusConceptSpec(chapter: 'Gymnosperms', concept: 'Pinus, Cycas coralloid roots and naked ovule features'),
    SyllabusConceptSpec(chapter: 'Seed Biology', concept: 'Albuminous vs non-albuminous seeds and dormancy'),
    SyllabusConceptSpec(chapter: 'Ecology: Organisms', concept: 'Abiotic adaptations, age pyramids and exponential/logistic growth'),
    SyllabusConceptSpec(chapter: 'Population Interactions', concept: 'Mutualism, commensalism, parasitism and competitive exclusion'),
    SyllabusConceptSpec(chapter: 'Ecosystem', concept: 'GPP/NPP, decomposition steps and ecological pyramids'),
    SyllabusConceptSpec(chapter: 'Ecological Succession', concept: 'Hydrarch vs xerarch primary succession and climax community'),
    SyllabusConceptSpec(chapter: 'Nutrient Cycling', concept: 'Phosphorus vs carbon cycle and ecosystem services'),
    SyllabusConceptSpec(chapter: 'Biodiversity', concept: 'Species-area relationship (log S = log C + Z log A) and hotspots'),
    SyllabusConceptSpec(chapter: 'Conservation', concept: 'In-situ national parks vs ex-situ cryopreservation and Red Data Book'),
    SyllabusConceptSpec(chapter: 'Environmental Issues', concept: 'Electrostatic precipitator, eutrophication and ozone depletion'),
    SyllabusConceptSpec(chapter: 'Plant Water Relations', concept: 'Imbibition, plasmolysis and root pressure guttation'),
    SyllabusConceptSpec(chapter: 'Vernalization', concept: 'Low-temperature flowering induction and seed viability'),
    SyllabusConceptSpec(chapter: 'Bioenergetics', concept: 'Fermentation lactic/alcoholic yield comparisons'),
  ];

  static const List<SyllabusConceptSpec> zoologyConcepts = [
    SyllabusConceptSpec(chapter: 'Diversity of Living', concept: 'Porifera, Coelenterata and Platyhelminthes symmetry/coelom'),
    SyllabusConceptSpec(chapter: 'Invertebrates', concept: 'Annelida, Arthropoda and Mollusca excretory/respiratory organs'),
    SyllabusConceptSpec(chapter: 'Chordata', concept: 'Cyclostomata, Pisces, Amphibia, Reptilia, Aves and Mammalia traits'),
    SyllabusConceptSpec(chapter: 'Animal Tissues', concept: 'Epithelial, connective, muscular and neural tissue junctions'),
    SyllabusConceptSpec(chapter: 'Structural Organization', concept: 'Cockroach (Periplaneta) mouthparts, heart chambers and Malpighian tubules'),
    SyllabusConceptSpec(chapter: 'Digestion & Absorption', concept: 'Human dental formula, gastric enzymes, bile and absorption'),
    SyllabusConceptSpec(chapter: 'Breathing & Gases', concept: 'Respiratory volumes (TV, IRV, VC), Bohr effect and O2 dissociation curve'),
    SyllabusConceptSpec(chapter: 'Body Fluids & Circulation', concept: 'ABO/Rh compatibility, cardiac cycle ECG (P-QRS-T) and double circulation'),
    SyllabusConceptSpec(chapter: 'Excretory System', concept: 'Nephron counter-current mechanism, GFR regulation and RAAS'),
    SyllabusConceptSpec(chapter: 'Locomotion & Movement', concept: 'Sarcomere sliding filament model (actin/myosin) and human joints'),
    SyllabusConceptSpec(chapter: 'Neural Control', concept: 'Resting membrane potential, action impulse propagation and synapse'),
    SyllabusConceptSpec(chapter: 'Sensory & Brain', concept: 'Forebrain/midbrain/hindbrain centers, eye retina and ear cochlea'),
    SyllabusConceptSpec(chapter: 'Endocrine System', concept: 'Pituitary, thyroid, adrenal hormones and second messenger cAMP'),
    SyllabusConceptSpec(chapter: 'Human Reproduction', concept: 'Spermatogenesis, oogenesis, hormonal regulation of menstrual cycle'),
    SyllabusConceptSpec(chapter: 'Embryonic Development', concept: 'Cleavage, morula, blastocyst implantation, placenta and parturition'),
    SyllabusConceptSpec(chapter: 'Reproductive Health', concept: 'Contraceptive IUDs/pills and ART (IVF-ET, ZIFT, GIFT, ICSI)'),
    SyllabusConceptSpec(chapter: 'Genetics in Humans', concept: 'Pedigree analysis of autosomal/X-linked recessive disorders'),
    SyllabusConceptSpec(chapter: 'Chromosomal Disorders', concept: 'Down, Klinefelter and Turner syndrome karyotypes'),
    SyllabusConceptSpec(chapter: 'Evolution', concept: 'Miller-Urey experiment, homologous vs analogous organs and convergent'),
    SyllabusConceptSpec(chapter: 'Population Genetics', concept: 'Hardy-Weinberg equilibrium (p^2 + 2pq + q^2 = 1) and drift'),
    SyllabusConceptSpec(chapter: 'Human Evolution', concept: 'Dryopithecus to Homo sapiens cranial capacity progression'),
    SyllabusConceptSpec(chapter: 'Human Diseases', concept: 'Malaria Plasmodium life cycle, typhoid Widal and filariasis'),
    SyllabusConceptSpec(chapter: 'Immunology', concept: 'Innate vs acquired B/T cells, IgG/IgA/IgE structure and vaccines'),
    SyllabusConceptSpec(chapter: 'AIDS & Cancer', concept: 'HIV retrovirus reverse transcription, oncogenes and biopsy diagnosis'),
    SyllabusConceptSpec(chapter: 'Drug & Alcohol Abuse', concept: 'Opioids, cannabinoids, coca alkaloids and adolescent effects'),
    SyllabusConceptSpec(chapter: 'Animal Husbandry', concept: 'MOET superovulation breeding, apiculture and pisciculture'),
    SyllabusConceptSpec(chapter: 'Parasitic Protozoans', concept: 'Entamoeba histolytica and Trypanosoma modes of transmission'),
    SyllabusConceptSpec(chapter: 'Frog Anatomy', concept: 'Rana tigrina cutaneous/pulmonary respiration and hepatic portal'),
    SyllabusConceptSpec(chapter: 'Blood Clotting', concept: 'Prothrombin -> thrombin -> fibrin cascade and Ca2+/Vitamin K'),
    SyllabusConceptSpec(chapter: 'Synovial & Axial Skeleton', concept: 'Ribs (true/false/floating), vertebrae and pectoral girdle'),
    SyllabusConceptSpec(chapter: 'Renal Disorders', concept: 'Uremia, renal calculi, glomerulonephritis and hemodialysis'),
    SyllabusConceptSpec(chapter: 'Cardiac Regulation', concept: 'SA/AV nodal conduction and parasympathetic/sympathetic control'),
    SyllabusConceptSpec(chapter: 'Hormonal Feedback', concept: 'Insulin/glucagon antagonism and parathyroid/calcitonin Ca balance'),
    SyllabusConceptSpec(chapter: 'Hemoglobin Transport', concept: 'CO2 transport as bicarbonate (chloride shift) in RBCs'),
    SyllabusConceptSpec(chapter: 'DNA Fingerprinting', concept: 'VNTR satellite markers (Alec Jeffreys) and forensic matching'),
    SyllabusConceptSpec(chapter: 'Human Genome Project', concept: 'Sequencing methodologies (ESTs, BAC/YAC) and SNP applications'),
    SyllabusConceptSpec(chapter: 'Applied Genetics', concept: 'Hemophilia, thalassemia (alpha/beta globin) and PKU inheritance'),
    SyllabusConceptSpec(chapter: 'Allergy & Autoimmunity', concept: 'Mast cell histamine/serotonin release and myasthenia gravis'),
    SyllabusConceptSpec(chapter: 'Vertebrate Hearts', concept: 'Single vs incomplete double vs complete 4-chambered circulation'),
    SyllabusConceptSpec(chapter: 'Biosafety & Biopiracy', concept: 'GEAC approvals, patent ethics and transgenic animal models'),
  ];

  static List<SyllabusConceptSpec> conceptsForSection(String sectionName) {
    final s = sectionName.trim().toLowerCase();
    if (s.contains('math')) return mathematicsConcepts;
    if (s.contains('phys')) return physicsConcepts;
    if (s.contains('chem')) return chemistryConcepts;
    if (s.contains('bot')) return botanyConcepts;
    if (s.contains('zoo')) return zoologyConcepts;
    if (s.contains('bio')) {
      return [...botanyConcepts, ...zoologyConcepts];
    }
    return [
      ...physicsConcepts,
      ...chemistryConcepts,
      ...mathematicsConcepts,
    ];
  }

  /// Generates a full non-overlapping Q1..QN blueprint plan from [sectionPlan].
  static List<PlannedQuestionSlot> buildDefaultBlueprint({
    required List<SectionAllocation> sectionPlan,
    required String difficultyProfile,
    String syllabusFocus = '',
    int? seed,
  }) {
    final rng = Random(seed ?? DateTime.now().millisecondsSinceEpoch);
    final focusTerms = syllabusFocus
        .split(RegExp(r'[,;\n]+'))
        .map((e) => e.trim().toLowerCase())
        .where((e) => e.isNotEmpty)
        .toList();

    final slots = <PlannedQuestionSlot>[];
    var qNum = 1;

    for (final sec in sectionPlan) {
      final basePool = List<SyllabusConceptSpec>.from(
        conceptsForSection(sec.name),
      );

      // Prioritize concepts matching lecturer focus keywords, shuffle within groups.
      basePool.shuffle(rng);
      if (focusTerms.isNotEmpty) {
        basePool.sort((a, b) {
          final aMatch = focusTerms.any(
            (t) =>
                a.chapter.toLowerCase().contains(t) ||
                a.concept.toLowerCase().contains(t),
          );
          final bMatch = focusTerms.any(
            (t) =>
                b.chapter.toLowerCase().contains(t) ||
                b.concept.toLowerCase().contains(t),
          );
          if (aMatch == bMatch) return 0;
          return aMatch ? -1 : 1;
        });
      }

      for (var i = 0; i < sec.targetCount; i++) {
        final spec = basePool[i % basePool.length];
        final passNo = i ~/ basePool.length;
        final conceptText = passNo == 0
            ? spec.concept
            : '${spec.concept} (Variant ${passNo + 1})';

        final diff = _pickDifficulty(
          profile: difficultyProfile,
          index: i,
          rng: rng,
        );
        final arch = archetypes[(qNum + i) % archetypes.length];

        slots.add(
          PlannedQuestionSlot(
            number: qNum,
            section: sec.name,
            chapter: spec.chapter,
            concept: conceptText,
            difficulty: diff,
            archetype: arch,
          ),
        );
        qNum++;
      }
    }

    return slots;
  }

  static String _pickDifficulty({
    required String profile,
    required int index,
    required Random rng,
  }) {
    final l = profile.toLowerCase();
    if (l.contains('easy') || l.contains('found')) return 'Easy';
    if (l.contains('hard') || l.contains('rank')) return 'Hard';
    if (l.contains('standard') || l.contains('medium')) {
      return (index % 4 == 0) ? 'Hard' : 'Medium';
    }
    // Authentic EAMCET balanced mix: ~35% Easy, ~45% Medium, ~20% Hard
    final roll = rng.nextInt(20);
    if (roll < 7) return 'Easy';
    if (roll < 16) return 'Medium';
    return 'Hard';
  }
}
