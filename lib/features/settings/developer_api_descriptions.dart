class DeveloperApiDescription {
  const DeveloperApiDescription(this.title, this.purpose);
  final String title;
  final String purpose;
}

const mobileIdentityDescriptions = <String, DeveloperApiDescription>{};

DeveloperApiDescription describeDeveloperEndpoint(String source) =>
    DeveloperApiDescription(source, '');
