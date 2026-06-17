export interface CatalogCompanion {
  id: string;
  displayName: string;
  tagline: string;
  manifest: string;
  svg: string;
}

export interface Catalog {
  schemaVersion: number;
  companions: CatalogCompanion[];
}
