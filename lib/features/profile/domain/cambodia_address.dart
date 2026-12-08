class CambodiaCommune {
  const CambodiaCommune({
    required this.nameEn,
    required this.nameKm,
    this.postalCode,
  });

  final String nameEn;
  final String nameKm;
  final String? postalCode;

  String localizedName(bool isKm) => isKm ? nameKm : nameEn;
}

class CambodiaDistrict {
  const CambodiaDistrict({
    required this.nameEn,
    required this.nameKm,
    required this.communes,
  });

  final String nameEn;
  final String nameKm;
  final List<CambodiaCommune> communes;

  String localizedName(bool isKm) => isKm ? nameKm : nameEn;
}

class CambodiaProvince {
  const CambodiaProvince({
    required this.code,
    required this.nameEn,
    required this.nameKm,
    required this.districts,
  });

  final String code;
  final String nameEn;
  final String nameKm;
  final List<CambodiaDistrict> districts;

  String localizedName(bool isKm) => isKm ? nameKm : nameEn;
}

abstract final class CambodiaAddressData {
  static const List<CambodiaProvince> provinces = [
    CambodiaProvince(
      code: 'PP',
      nameEn: 'Phnom Penh',
      nameKm: 'រាជធានីភ្នំពេញ',
      districts: [
        CambodiaDistrict(
          nameEn: 'Doun Penh',
          nameKm: 'ខណ្ឌដូនពេញ',
          communes: [
            CambodiaCommune(nameEn: 'Phsar Thmey 1', nameKm: 'ផ្សារថ្មីទី ១', postalCode: '120201'),
            CambodiaCommune(nameEn: 'Phsar Thmey 2', nameKm: 'ផ្សារថ្មីទី ២', postalCode: '120202'),
            CambodiaCommune(nameEn: 'Phsar Thmey 3', nameKm: 'ផ្សារថ្មីទី ៣', postalCode: '120203'),
            CambodiaCommune(nameEn: 'Chey Chumneah', nameKm: 'ជ័យជំនះ', postalCode: '120205'),
            CambodiaCommune(nameEn: 'Chakto Mukh', nameKm: 'ចតុមុខ', postalCode: '120207'),
          ],
        ),
        CambodiaDistrict(
          nameEn: 'Chamkar Mon',
          nameKm: 'ខណ្ឌចំការមន',
          communes: [
            CambodiaCommune(nameEn: 'Tonle Basak', nameKm: 'ទន្លេបាសាក់', postalCode: '120101'),
            CambodiaCommune(nameEn: 'Tuol Tumpung 1', nameKm: 'ទួលទំពូងទី ១', postalCode: '120107'),
            CambodiaCommune(nameEn: 'Tuol Tumpung 2', nameKm: 'ទួលទំពូងទី ២', postalCode: '120108'),
            CambodiaCommune(nameEn: 'Boeng Trabaek', nameKm: 'បឹងត្របែក', postalCode: '120109'),
          ],
        ),
        CambodiaDistrict(
          nameEn: 'Boeng Keng Kang',
          nameKm: 'ខណ្ឌបឹងកេងកង',
          communes: [
            CambodiaCommune(nameEn: 'Boeng Keng Kang 1', nameKm: 'បឹងកេងកងទី ១', postalCode: '120102'),
            CambodiaCommune(nameEn: 'Boeng Keng Kang 2', nameKm: 'បឹងកេងកងទី ២', postalCode: '120103'),
            CambodiaCommune(nameEn: 'Boeng Keng Kang 3', nameKm: 'បឹងកេងកងទី ៣', postalCode: '120104'),
            CambodiaCommune(nameEn: 'Olympic', nameKm: 'អូឡាំពិក', postalCode: '120105'),
          ],
        ),
        CambodiaDistrict(
          nameEn: 'Tuol Kouk',
          nameKm: 'ខណ្ឌទួលគោក',
          communes: [
            CambodiaCommune(nameEn: 'Boeng Kak 1', nameKm: 'បឹងកក់ទី ១', postalCode: '120401'),
            CambodiaCommune(nameEn: 'Boeng Kak 2', nameKm: 'បឹងកក់ទី ២', postalCode: '120402'),
            CambodiaCommune(nameEn: 'Phsar Depou 1', nameKm: 'ផ្សារដេប៉ូទី ១', postalCode: '120403'),
            CambodiaCommune(nameEn: 'Tuek L\'ak 1', nameKm: 'ទឹកល្អក់ទី ១', postalCode: '120407'),
          ],
        ),
        CambodiaDistrict(
          nameEn: 'Sen Sok',
          nameKm: 'ខណ្ឌសែនសុខ',
          communes: [
            CambodiaCommune(nameEn: 'Phnom Penh Thmey', nameKm: 'ភ្នំពេញថ្មី', postalCode: '120801'),
            CambodiaCommune(nameEn: 'Tuek Thla', nameKm: 'ទឹកថ្លា', postalCode: '120802'),
            CambodiaCommune(nameEn: 'Khmuonh', nameKm: 'ឃ្មួញ', postalCode: '120803'),
            CambodiaCommune(nameEn: 'Ou Baek K\'am', nameKm: 'អូរបែកក្អម', postalCode: '120806'),
          ],
        ),
      ],
    ),
    CambodiaProvince(
      code: 'SR',
      nameEn: 'Siem Reap',
      nameKm: 'ខេត្តសៀមរាប',
      districts: [
        CambodiaDistrict(
          nameEn: 'Siem Reap Municipality',
          nameKm: 'ក្រុងសៀមរាប',
          communes: [
            CambodiaCommune(nameEn: 'Sla Kram', nameKm: 'ស្លក្រាម', postalCode: '170101'),
            CambodiaCommune(nameEn: 'Svay Dangkum', nameKm: 'ស្វាយដង្គំ', postalCode: '170102'),
            CambodiaCommune(nameEn: 'Kork Chak', nameKm: 'គោកចក', postalCode: '170103'),
            CambodiaCommune(nameEn: 'Sala Kamreuk', nameKm: 'សាលាកំរើក', postalCode: '170104'),
            CambodiaCommune(nameEn: 'Nokor Thum', nameKm: 'នគរធំ', postalCode: '170105'),
          ],
        ),
        CambodiaDistrict(
          nameEn: 'Prasat Bakong',
          nameKm: 'ស្រុកប្រាសាទបាគង',
          communes: [
            CambodiaCommune(nameEn: 'Bakong', nameKm: 'បាគង', postalCode: '170901'),
            CambodiaCommune(nameEn: 'Roluos', nameKm: 'រលួស', postalCode: '170903'),
          ],
        ),
      ],
    ),
    CambodiaProvince(
      code: 'BTB',
      nameEn: 'Battambang',
      nameKm: 'ខេត្តបាត់ដំបង',
      districts: [
        CambodiaDistrict(
          nameEn: 'Battambang Municipality',
          nameKm: 'ក្រុងបាត់ដំបង',
          communes: [
            CambodiaCommune(nameEn: 'Svay Pao', nameKm: 'ស្វាយប៉ោ', postalCode: '020101'),
            CambodiaCommune(nameEn: 'Prek Preah Sdach', nameKm: 'ព្រែកព្រះស្តេច', postalCode: '020102'),
            CambodiaCommune(nameEn: 'Rotanak', nameKm: 'រតនៈ', postalCode: '020103'),
            CambodiaCommune(nameEn: 'Chamkar Samraong', nameKm: 'ចំការសំរោង', postalCode: '020104'),
          ],
        ),
      ],
    ),
    CambodiaProvince(
      code: 'KDL',
      nameEn: 'Kandal',
      nameKm: 'ខេត្តកណ្តាល',
      districts: [
        CambodiaDistrict(
          nameEn: 'Ta Khmau Municipality',
          nameKm: 'ក្រុងតាខ្មៅ',
          communes: [
            CambodiaCommune(nameEn: 'Ta Khmau', nameKm: 'តាខ្មៅ', postalCode: '080101'),
            CambodiaCommune(nameEn: 'Prek Ho', nameKm: 'ព្រែកហូរ', postalCode: '080102'),
            CambodiaCommune(nameEn: 'Prek Ruessei', nameKm: 'ព្រែកឫស្សី', postalCode: '080103'),
            CambodiaCommune(nameEn: 'Doeum Mien', nameKm: 'ដើមមៀន', postalCode: '080104'),
          ],
        ),
      ],
    ),
    CambodiaProvince(
      code: 'SHV',
      nameEn: 'Preah Sihanouk',
      nameKm: 'ខេត្តព្រះសីហនុ',
      districts: [
        CambodiaDistrict(
          nameEn: 'Sihanoukville',
          nameKm: 'ក្រុងព្រះសីហនុ',
          communes: [
            CambodiaCommune(nameEn: 'Sangkat 1', nameKm: 'សង្កាត់លេខ ១', postalCode: '180101'),
            CambodiaCommune(nameEn: 'Sangkat 2', nameKm: 'សង្កាត់លេខ ២', postalCode: '180102'),
            CambodiaCommune(nameEn: 'Sangkat 3', nameKm: 'សង្កាត់លេខ ៣', postalCode: '180103'),
            CambodiaCommune(nameEn: 'Sangkat 4', nameKm: 'សង្កាត់លេខ ៤', postalCode: '180104'),
            CambodiaCommune(nameEn: 'Koh Rong', nameKm: 'កោះរ៉ុង', postalCode: '180105'),
          ],
        ),
      ],
    ),
    CambodiaProvince(
      code: 'KPC',
      nameEn: 'Kampong Cham',
      nameKm: 'ខេត្តកំពង់ចាម',
      districts: [
        CambodiaDistrict(
          nameEn: 'Kampong Cham Municipality',
          nameKm: 'ក្រុងកំពង់ចាម',
          communes: [
            CambodiaCommune(nameEn: 'Kampong Cham', nameKm: 'កំពង់ចាម', postalCode: '030101'),
            CambodiaCommune(nameEn: 'Boeng Kok', nameKm: 'បឹងកុក', postalCode: '030102'),
            CambodiaCommune(nameEn: 'Veal Vong', nameKm: 'វាលវង់', postalCode: '030103'),
          ],
        ),
      ],
    ),
  ];
}

